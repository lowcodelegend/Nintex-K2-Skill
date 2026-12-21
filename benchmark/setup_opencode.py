"""OpenCode 2 provider setup for a dedicated read-only benchmark agent."""
import argparse
import json
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import urlopen

PROVIDER = "k2-lmstudio"
AGENT = "k2-brief"
MODELS = {
    "qwen/qwen4-35b-a3b": "Qwen 4 35B A3B",
    "mistralai/mistral-5-nano-preview": "Mistral 5 Nano Preview 95B A7B",
    "unsloth/muse-glimmer-1.5-30b-gguf/muse-glimmer-1.5-30b-nvfp4.gguf": "Muse Glimmer 1.5 30B NVFP4",
}
SCHEMA = "https://opencode.ai/config.json"


def configuration(origin):
    url = urlsplit(origin)
    if (url.scheme != "https" or not url.hostname or url.username is not None or url.password is not None
            or url.path not in ("", "/") or url.query or url.fragment):
        raise ValueError("Supply the HTTPS origin of LM Studio, without credentials or paths.")
    root = origin.rstrip("/")
    rules = [dict(action="*", resource="*", effect="deny")]
    for action in ("read", "glob", "grep"):
        rules.append(dict(action=action, resource="*", effect="allow"))
    rules.append(dict(action="external_directory", resource="*", effect="deny"))
    agent = dict(mode="primary", description="Read only the business request and supplied K2 skill files.",
                 steps=20, permissions=rules)
    models = {key: dict(modelID=key, name=name, capabilities=dict(tools=True),
                        limit=dict(context=65536, output=8192)) for key, name in MODELS.items()}
    provider = dict(name="K2 benchmark via LM Studio", package="@opencode/ai/providers/openai-compatible",
                    settings=dict(baseURL=root + "/v1"), models=models)
    return {"$schema": SCHEMA, "providers": {PROVIDER: provider}, "agents": {AGENT: agent}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("origin", help="Trusted LM Studio HTTPS origin")
    parser.add_argument("--output", type=Path, help="New config or existing schema-only JSON configuration")
    args = parser.parse_args()
    config = configuration(args.origin)
    url = args.origin.rstrip("/") + "/api/v1/models"
    with urlopen(url, timeout=12) as response:
        if response.geturl() != url:
            raise ValueError("Check the LM Studio origin. Redirects are not accepted.")
        available = {m["key"]: m for m in json.load(response)["models"]}
    for key in MODELS:
        m = available.get(key)
        if not m or m["type"] != "llm" or m.get("capabilities", {}).get("trained_for_tool_use") is not True:
            raise ValueError("Missing model or tool support for " + key)
        print(PROVIDER + "/" + key, (m.get("quantization") or {}).get("name", "quantization unreported"))
    if not args.output:
        print(json.dumps(config, indent=2))
        return
    path = args.output
    if path.exists():
        prior = json.loads(path.read_text(encoding="utf-8-sig"))
        if prior == config:
            print("Configuration already in place.")
            return
        if prior not in ({}, {"$schema": SCHEMA}) or path.is_symlink():
            raise ValueError("Preserve your configuration. Merge the printed providers and agents entries manually.")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
    print("Configured", path)


if __name__ == "__main__":
    main()
