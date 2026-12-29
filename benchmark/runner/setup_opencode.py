"""OpenCode 2 provider setup for a dedicated K2 application author."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
from urllib.parse import urlsplit
from urllib.request import urlopen

PROVIDER = "k2-author-lab"
AGENT = "k2-author"
MODELS = {
    "qwen/qwen4-35b-a3b@q8_0": "Qwen 4 35B A3B Q8_0",
    "mistralai/mistral-5-nano-preview": "Mistral 5 Nano Preview 95B A7B",
    "unsloth/muse-glimmer-1.5-30b-gguf/muse-glimmer-1.5-30b-nvfp4.gguf": "Muse Glimmer 1.5 30B NVFP4",
    "muse-glimmer-1.5-30b@q8_0": "Muse Glimmer 1.5 30B Q8_0",
}
SCHEMA = "https://opencode.ai/config.json"
CONTEXT = 256_000
OUTPUT = 65_536
AGENT_STEPS = 60
QWEN, MISTRAL, GLIMMER, GLIMMER_Q8 = MODELS
# Explicit request bodies for OpenCode's OpenAI-compatible chat completions adapter.
# These are requested settings. A server can accept a field without applying it.
# Low is the default. It is the only level besides high that all three local models offer.
PREFERENCES = {
    QWEN: dict(reasoning_effort="low", temperature=1.0, top_p=0.95, top_k=20, min_p=0.0,
               presence_penalty=0.0, repeat_penalty=1.0),
    MISTRAL: dict(reasoning_effort="low", temperature=1.0, top_p=1.0, min_p=0.005),
    GLIMMER: dict(reasoning_effort="low", temperature=1.0, top_p=0.95, top_k=64),
    GLIMMER_Q8: dict(reasoning_effort="low", temperature=1.0, top_p=0.95, top_k=64),
}
# The local Chat Completions endpoint accepts "none" for this specific Qwen
# deployment. Its native API uses different terminology. Keep this opt-in.
EFFORTS={QWEN:("none","low","high","xhigh"),MISTRAL:("low","high"),GLIMMER:("low","medium","high","xhigh"),
         GLIMMER_Q8:("low","medium","high","xhigh")}

# LM Studio ignores the effort field for these Glimmer files and leaves them on extra high. Their chat
# template also reads a line in the instructions, with a number for each level.
STRENGTH={"low":8,"medium":32,"high":256,"xhigh":512}
STRENGTH_FILE="reasoning.md"

# Qwen's effort is only a sentence in its prompt, and long builds can ignore it. LM Studio obeys
# thinking_budget_tokens, but a limit of 1,000 per answer saved no tokens in a full build (K2L-0230).

def strength(key,effort=None):
    """The instruction line that sets the effort of a Glimmer model. None for models that accept the field."""
    return f"Reasoning strength: {STRENGTH[preferences(key,effort)['reasoning_effort']]}." if key in (GLIMMER,GLIMMER_Q8) else None


def preferences(key,effort=None):
    options=PREFERENCES[key].copy()
    if effort is not None:
        if effort not in EFFORTS[key]:
            raise ValueError("Choose a supported effort for this model from "+", ".join(EFFORTS[key]))
        options["reasoning_effort"]=effort
    return options


def model_config(key,effort=None):
    return dict(modelID=key, name=MODELS[key], capabilities=dict(tools=True),
                compatibility=dict(maxTokensField="max_tokens"),
                limit=dict(context=CONTEXT, output=OUTPUT),
                body=dict(max_tokens=OUTPUT, **preferences(key,effort)))


PACKET_CLIS=("k2build","data-access","queries","k2smartbox","k2forms","k2wf")


def lookup_command(skills):
    """Only trusted installed code, never a program supplied by the author."""
    shell=shutil.which("pwsh")
    script=(skills/"k2-builder"/"scripts"/"k2schema.ps1").resolve(strict=True)
    if not shell or not script.is_relative_to(skills.resolve(strict=True)):
        raise ValueError("Use PowerShell 7.5 and an installed schema lookup CLI.")
    # Microsoft Store execution aliases are launchable but cannot be resolved as links.
    return [str(Path(shell).absolute()),"-NoProfile","-NonInteractive","-File",str(script),
            "-Stdio","-Only",",".join(PACKET_CLIS)]


def check_lookup(skills):
    """Check the installed read-only tool before reserving a run or charging agent time."""
    command=lookup_command(skills)
    batch=[dict(jsonrpc="2.0",id=0,method="initialize",params=dict(protocolVersion="2025-03-26")),
           dict(jsonrpc="2.0",method="notifications/initialized")]
    batch.extend(dict(jsonrpc="2.0",id=i,method="tools/call",params=dict(name="lookup",arguments=dict(cli=cli)))
                 for i,cli in enumerate(PACKET_CLIS,1))
    fields=("PanelControl.kind","PanelControl.style")
    batch.append(dict(jsonrpc="2.0",id=len(PACKET_CLIS)+1,method="tools/call",
                      params=dict(name="lookup",arguments=dict(cli="k2forms",at=",".join(fields)))))
    try:
        probe=subprocess.run(command,input="".join(json.dumps(v)+"\n" for v in batch),
                             capture_output=True,text=True,encoding="utf-8",check=True,timeout=20)
        replies=[json.loads(line) for line in probe.stdout.splitlines()]
        if [r["id"] for r in replies]!=list(range(len(PACKET_CLIS)+2)):
            raise ValueError("Unexpected lookup replies.")
        for cli,reply in zip(PACKET_CLIS,replies[1:]):
            out=reply["result"]
            if out["isError"] or not out["content"][0]["text"].startswith(cli+" root "):
                raise ValueError("Cannot inspect "+cli+".")
        grouped=replies[-1]["result"]
        if grouped["isError"] or not all("k2forms "+key+" " in grouped["content"][0]["text"] for key in fields):
            raise ValueError("Update the installed lookup tool to support grouped fields.")
    except (OSError,subprocess.SubprocessError,KeyError,IndexError,TypeError,ValueError,AttributeError) as exc:
        raise ValueError("Check the installed K2 lookup tool, grouped field support and all six CLI schemas before authoring.") from exc


def configuration(origin,model=None,effort=None,*,lookup=None):
    url = urlsplit(origin)
    if (url.scheme != "https" or not url.hostname or url.username is not None or url.password is not None
            or url.path not in ("", "/") or url.query or url.fragment):
        raise ValueError("Supply the HTTPS origin of LM Studio, without credentials or paths.")
    root = origin.rstrip("/")
    rules = [dict(action="*", resource="*", effect="deny")]
    for action in ("read", "glob", "grep"):
        rules.append(dict(action=action, resource="*", effect="allow"))
    # The prompt forbids web use. Leave the tools reachable so the receipt can
    # compare what the agent did with what it says it did.
    for action in ("webfetch", "websearch", "websearch_*"):
        rules.append(dict(action=action, resource="*", effect="allow"))
    rules.append(dict(action="edit", resource="out/*", effect="allow"))
    rules.append(dict(action="external_directory", resource="*", effect="deny"))
    agent = dict(mode="primary", description="Author K2 manifests in out/. Consult the supplied skill files.",
                 steps=AGENT_STEPS, permissions=rules)
    if model is not None and model not in MODELS or effort is not None and model is None:
        raise ValueError("Choose a configured model before setting effort.")
    models = {key: model_config(key,effort if key==model else None) for key in MODELS}
    provider = dict(name="K2 benchmark via LM Studio", package="@opencode/ai/providers/openai-compatible",
                    settings=dict(baseURL=root + "/v1"), models=models)
    # One prompt at a time: a summary written in the background is a second copy of a long
    # conversation, and the two can push each other out of the server's shared context.
    config={"$schema": SCHEMA, "providers": {PROVIDER: provider}, "agents": {AGENT: agent},
            "compaction": dict(background=False)}
    if model and strength(model,effort):
        config["instructions"]=["./"+STRENGTH_FILE]
    if lookup is not None:
        rules.append(dict(action="k2schema_lookup",resource="*",effect="allow"))
        config["mcp"]=dict(servers=dict(k2schema=dict(type="local",command=lookup,codemode=False)))
    return config


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("origin", help="Trusted LM Studio HTTPS origin")
    parser.add_argument("--output", type=Path, help="New, empty or unchanged K2 benchmark configuration")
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
        if (m.get("max_context_length") or 0) < CONTEXT:
            raise ValueError("Insufficient maximum context for " + key)
        effort = PREFERENCES[key]["reasoning_effort"]
        options = (m["capabilities"].get("reasoning") or {}).get("allowed_options", [])
        status = "advertised" if effort in options else "not advertised by this server"
        print(PROVIDER + "/" + key, (m.get("quantization") or {}).get("name", "quantization unreported"),
              f"requested {effort} ({status}), context {CONTEXT}, output {OUTPUT}")
    if not args.output:
        print(json.dumps(config, indent=2))
        return
    path = args.output
    if path.is_symlink():
        raise ValueError("Choose a regular configuration file.")
    if path.exists():
        prior = json.loads(path.read_text(encoding="utf-8-sig"))
        if prior == config:
            print("Configuration already in place.")
            return
        if prior not in ({}, {"$schema": SCHEMA}):
            raise ValueError("Choose a new file. Existing configuration preserved.")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
    print("Configured", path)


if __name__ == "__main__":
    main()
