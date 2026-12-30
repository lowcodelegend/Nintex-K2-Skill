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
    base = model.split("@")[0]
    found = [m for m in state["models"] if m["key"] == model] or \
            [m for m in state["models"] if m["key"] == base and model in (m.get("variants") or [])]
    if len(found) != 1 or found[0].get("max_context_length", 0) < CONTEXT:
        raise ValueError("Check the model key and available context window.")
    active = found[0].get("loaded_instances", [])
    if not active:
        return None
    if len(active) != 1 or active[0]["id"] not in (model, base):
        raise ValueError("Multiple instances or an unexpected model alias. Check the server.")
    config = active[0]["config"]
    if config.get("context_length", 0) < CONTEXT:
        raise ValueError("Check the running model's context. No load settings were changed.")
    settings={k: config[k] for k in ("context_length", "speculative_draft_mtp", "num_experts",
                                    "offload_kv_cache_to_gpu", "parallel") if k in config}
    quant=(found[0].get("quantization") or {}).get("name")
    advertised=((found[0].get("capabilities") or {}).get("reasoning") or {}).get("allowed_options")
    if quant and found[0]["key"] == model:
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
    older = origin.rstrip("/") + "/api/v0"
    client = client or build_opener(Direct())

    def post(path, body, timeout):
        request = Request(root + path, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
        with client.open(request, timeout=timeout) as response:
            return json.load(response)

    def state():
        with client.open(root + "/models", timeout=15) as response:
            return json.load(response)

    def running():
        # Version 1 of the API hides a loaded copy when it isn't the model's default quantization. Version 0 shows it.
        with client.open(older + "/models", timeout=15) as response:
            return {m["id"]: m.get("loaded_context_length") or 0 for m in json.load(response)["data"] if m.get("state") == "loaded"}

    def quantization():
        """The version that really answers. Listings name the default one."""
        body = dict(model=model, messages=[dict(role="user", content="Return the word ready.")], max_tokens=2)
        request = Request(older + "/chat/completions", data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
        with client.open(request, timeout=300) as response:
            return (json.load(response).get("model_info") or {}).get("quant") or ""

    def right_version():
        return "@" not in model or quantization().lower() == model.split("@")[1].lower()

    # The server lists a chosen version under its full name or under the plain one, depending on which it was set to use.
    names = (model, model.split("@")[0])

    def find(now):
        return next((key for key in names if key in now), None)

    def active():
        # A second loaded model can push this one off the GPU and make every timing wrong.
        now = running()
        mine = find(now)
        others = [key for key in now if key != mine]
        if others:
            raise ValueError("Unload these models first, or use --unload: "+", ".join(others)+".")
        settings = window(state(), model)
        if mine is None:
            return None
        if now[mine] < CONTEXT:
            raise ValueError("Check the running model's context. No load settings were changed.")
        return settings or dict(context_length=now[mine])

    if unload:
        for key in running():
            if key not in names or not right_version():
                post("/models/unload", dict(instance_id=key), 60)
    existing = active()
    if existing is None:
        try:
            post("/models/load", dict(model=model, context_length=CONTEXT), 300)
        except HTTPError as exc:
            if exc.code < 500 and not (exc.code == 404 and "@" in model):
                raise ValueError("The server refused to load the model.") from None
            if exc.code == 404:
                # The load command only knows the version selected on the server. An ordinary request loads the one it names.
                right_version()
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
    if not right_version():
        raise ValueError("The server answers with another quantization of this model. Use --unload.")
    if "@" in model:
        config["quantization"] = model.split("@")[1].upper()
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
