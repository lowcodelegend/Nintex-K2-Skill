"""Check every generated field through the same read-only stdio tool a coding agent sees."""
import argparse
import json
from pathlib import Path
import subprocess


def request(number, name, params):
    return json.dumps(dict(jsonrpc="2.0", id=number, method=name, params=params))


def ask(number, **args):
    return request(number, "tools/call", dict(name="lookup", arguments=args))


def exchange(script, lines, *flags):
    batch = ("\n".join(lines)+"\n").encode("utf-8")
    args = ["pwsh", "-NoProfile", "-NonInteractive", "-File", str(script), "-Stdio", *flags]
    result = subprocess.run(args, input=batch, capture_output=True, timeout=60, check=True)
    replies = [json.loads(line) for line in result.stdout.decode("utf-8-sig").splitlines()]
    assert all(r.get("jsonrpc") == "2.0" for r in replies)
    return replies


def fields(path, obj):
    for name, node in obj.get("properties", {}).items():
        key = path+"."+name if path else name
        yield key, name in obj.get("required", [])
        yield from fields(key, node.get("items", node))


def main(skills):
    script = skills/"k2-builder/scripts/k2schema.ps1"
    queries = []
    for path in sorted(skills.glob("k2-*/assets/schemas/*.schema.json")):
        schema = json.loads(path.read_text(encoding="utf-8-sig"))
        cli = path.name.split(".")[0]
        for model, obj in {"":schema, **schema.get("$defs", {})}.items():
            queries.append((cli, model, None))
            queries.extend((cli, key, required) for key, required in fields(model, obj))
    assert queries
    lines = [ask(i, cli=cli, at=key) for i, (cli,key,_) in enumerate(queries)]
    responses = exchange(script, lines)
    assert len(responses) == len(queries)
    for i, (response, query) in enumerate(zip(responses, queries)):
        cli, key, mandatory = query
        assert response["id"] == i and not response["result"]["isError"], query
        text = response["result"]["content"][0]["text"]
        assert text.startswith(cli+" ") and len(text) <= 3000, query
        if mandatory is not None:
            assert ("(required)" in text.splitlines()[0]) == mandatory, query
    print("Read",len(queries),"roots, types and fields in one local stdio session.")
    lines = [
        request(1,"initialize",{"protocolVersion":"2025-06-18"}),
        '{"jsonrpc":"2.0","method":"notifications/initialized"}',
        request(2,"tools/list",{}),
        ask(3,cli="k2wf"), ask(4,cli="k2forms",at="../secret"),
        ask(5,cli="k2forms",manifest="extra"), ask(6,cli="k2forms",at="PanelControl.unrecognized"),
        ask(7,cli="k2forms",at=["array"]), request(8,"unknown",{}), '{',
        ask(9,cli="k2forms",at="application.views.0.commandPanel.rows[].cells.kind"),
        ask(10,cli="k2forms",at=",".join(["root"]*9)),
        ask(11,cli="k2forms",at="types, ../secret"),
        ask(12,cli="k2forms",at="PanelControl.kind, PanelControl.style,PanelControl.hint,SmartBoxStep.method"),
        ask(13,cli="k2forms",at="types.CommandPanel,types.PanelRow"),
        ask(14,cli="k2forms",at="types.application.views"),
        ask(15,cli="k2forms",at="ApplicationOptions,Form,View,PanelControl"),
        ask(16,cli="k2forms",at="application.Form"),
        ask(17,cli="k2forms",at="PanelControl.kind,AbsentType,PanelControl.style"),
        ask(18,cli="k2forms",at="PanelControl.kind,../secret"),
        ask(19,cli="k2forms",at="CommandRule,CommandPanel,PanelControl,PanelRow,SmartBoxStep,View.type,Form.name,PanelControl.kind"),
        ask(20,cli="k2forms",at="forms"),
    ]
    replies = exchange(script, lines, "-Only", "k2forms")
    assert [r["id"] for r in replies] == [1,2,3,4,5,6,7,8,None,*range(9,21)]
    assert replies[0]["result"]["protocolVersion"] == "2025-06-18"
    tool, = replies[1]["result"]["tools"]
    assert tool["name"] == "lookup" and tool["annotations"]["readOnlyHint"]
    assert tool["inputSchema"]["properties"]["cli"]["enum"] == ["k2forms"]
    assert all(r["result"]["isError"] for r in replies[2:7])
    assert replies[7]["error"]["code"] == -32601 and replies[8]["error"]["code"] == -32700
    assert "FilePostBack|DropDown" in replies[9]["result"]["content"][0]["text"]
    assert replies[10]["result"]["isError"] and replies[11]["result"]["isError"]
    assert not replies[12]["result"]["isError"]
    grouped = replies[12]["result"]["content"][0]["text"]
    assert grouped.splitlines()==[responses[queries.index(("k2forms",key,required))]["result"]["content"][0]["text"]
                                  for key, required in [("PanelControl.kind",True),("PanelControl.style",False),
                                                        ("PanelControl.hint",False),("SmartBoxStep.method",True)]]
    named = replies[13]["result"]
    assert not named["isError"] and all(t in named["content"][0]["text"] for t in ("k2forms CommandPanel","k2forms PanelRow"))
    assert replies[14]["result"]["isError"]
    short = replies[15]["result"]
    assert not short["isError"]
    assert all("k2forms "+name+" " in short["content"][0]["text"]
               for name in ("ApplicationOptions","FormDefinition","ViewDefinition","PanelControl"))
    assert replies[16]["result"]["isError"]
    partial=replies[17]["result"]
    assert partial["isError"] and all(s in partial["content"][0]["text"]
                                      for s in ("FilePostBack|DropDown","AbsentType","destructiveaction"))
    unsafe=replies[18]["result"]
    assert unsafe["isError"] and not any(s in unsafe["content"][0]["text"] for s in ("FilePostBack","secret"))
    wide=replies[19]["result"]
    assert not wide["isError"] and wide["content"][0]["text"].count("k2forms ")==8
    hint=replies[20]["result"]
    assert hint["isError"] and "root.application.forms" in hint["content"][0]["text"]
    print("Checked protocol, CLI allow-list, grouped and qualified lookups, bad arguments and recovery.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--skills", type=Path, default=Path(__file__).resolve().parents[1]/"skills")
    main(parser.parse_args().skills)
