"""Warm one approved local model before scoring. No benchmark input or K2 access."""
import argparse
import json
import sys
import time
from http.client import HTTPException
from urllib.error import HTTPError
from urllib.request import HTTPRedirectHandler, Request, build_opener

from setup_opencode import CONTEXT, MODELS, configuration


class Direct(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise ValueError("Use the direct LM Studio origin.")


READY_SECONDS = 1200


class Unfinished(ValueError):
    """The stream ended early, for example because a gateway dropped it."""


def window(state, model):
    found = [m for m in state["models"] if m["key"] == model]
    if len(found) != 1 or found[0].get("max_context_length", 0) < CONTEXT:
        raise ValueError("Check the model key and available context window.")
    active = found[0].get("loaded_instances", [])
    if not active:
        return None
    if len(active) != 1 or active[0]["id"] != model:
        raise ValueError("Multiple instances or an unexpected model alias. Check the server.")
    config = active[0]["config"]
    if config.get("context_length", 0) < CONTEXT:
        raise ValueError("Check the running model's context. No load settings were changed.")
    settings={k: config[k] for k in ("context_length", "speculative_draft_mtp", "num_experts",
                                    "offload_kv_cache_to_gpu", "parallel") if k in config}
    quant=(found[0].get("quantization") or {}).get("name")
    advertised=((found[0].get("capabilities") or {}).get("reasoning") or {}).get("allowed_options")
    if quant:
        settings["quantization"]=quant
    if advertised:
        settings["advertisedEfforts"]=advertised
    return settings


def completed(stream, progress):
    """Consume LM Studio's data events, never retaining chat text or server logs."""
    last = -1
    for line in stream:
        if not line.startswith(b"data:"):
            continue
        payload = line[5:].strip()
        if payload == b"[DONE]":
            break
        event = json.loads(payload)
        kind = event["type"]
        if kind == "model_load.progress":
            # The last few percent can take minutes when loading a large MoE model.
            value = event["progress"]
            if not 0 <= value <= 1:
                raise ValueError("Unexpected model load progress.")
            current = int(1000 * value) / 10 if value >= 0.9 else int(100 * value)
            if last < current:
                progress(current)
                last = current
        elif kind == "error" or event.get("error"):
            raise ValueError("Model startup failed. Check the LM Studio runtime log.")
        elif kind == "chat.end":
            result = event["result"]
            stats = result.get("stats", {})
            return {k: stats[k] for k in ("model_load_time_seconds", "time_to_first_token_seconds",
                                           "input_tokens", "total_output_tokens") if k in stats}
    raise Unfinished("No completion event. Inspect model state before retrying.")


def warm(origin, model, progress, client=None, unload=False, wait=time.sleep):
    configuration(origin)
    if model not in MODELS:
        raise ValueError("Use a configured model key.")
    root = origin.rstrip("/") + "/api/v1"
    client = client or build_opener(Direct())

    def post(path, body, timeout):
        request = Request(root + path, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
        with client.open(request, timeout=timeout) as response:
            return json.load(response)

    def state():
        with client.open(root + "/models", timeout=15) as response:
            return json.load(response)

    def active():
        # A second loaded model can push this one off the GPU and make every timing wrong.
        now = state()
        others = [m["key"] for m in now["models"] if m["key"] != model and m.get("loaded_instances")]
        if others:
            raise ValueError("Unload these models first, or use --unload: "+", ".join(others)+".")
        return window(now, model)

    if unload:
        for other in state()["models"]:
            for instance in other.get("loaded_instances", []) if other["key"] != model else []:
                post("/models/unload", dict(instance_id=instance["id"]), 60)
    existing = active()
    if existing is None:
        try:
            post("/models/load", dict(model=model, context_length=CONTEXT), 300)
        except HTTPError as exc:
            if exc.code < 500:
                raise ValueError("The server refused to load the model.") from None
        except (OSError, HTTPException, ValueError):
            pass
        # A gateway can drop a long load request while the server carries on.
        for _ in range(48):
            if active():
                break
            wait(5)
        else:
            raise ValueError("The model did not load. Check the LM Studio log.")
    body = dict(model=model, input="Return the word ready.", max_output_tokens=2, store=False, stream=True)
    req = Request(root + "/chat", data=json.dumps(body).encode(),
                  headers={"Content-Type": "application/json", "Accept": "text/event-stream"})
    start = time.monotonic()
    # LM Studio can list a large model as loaded while the last few percent still take minutes.
    # Only a reply proves that it is ready, so ask again until one arrives.
    for attempt in range(40):
        try:
            with client.open(req, timeout=600) as response:
                stats = completed(response, progress)
            break
        except HTTPError as exc:
            if exc.code < 500:
                raise ValueError("The server refused the test request.") from None
        except (OSError, HTTPException, Unfinished):
            pass
        if time.monotonic() - start > READY_SECONDS:
            raise ValueError("The model did not answer in time. Check the LM Studio log.")
        wait(10)
    else:
        raise ValueError("The model did not answer. Check the LM Studio log.")
    seconds = round(time.monotonic() - start, 3)
    config = active()
    if not config:
        raise ValueError("Model absent after startup.")
    return dict(model=model, warmupSeconds=seconds, alreadyLoaded=existing is not None,
                settings=config, statistics=stats)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("origin", help="Direct HTTPS origin of your trusted LM Studio host")
    parser.add_argument("model", choices=MODELS)
    parser.add_argument("--unload", action="store_true", help="Unload every other model on that server first")
    args = parser.parse_args()
    try:
        start = time.monotonic()
        print(json.dumps(warm(args.origin, args.model,
                              lambda n: print(f"Loading {n:g}% after {time.monotonic()-start:.1f}s",
                                              file=sys.stderr, flush=True), unload=args.unload), indent=2))
    except (OSError, ValueError, KeyError, TypeError) as exc:
        sys.exit("Readiness check failed. " + str(exc))
