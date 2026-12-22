"""Export the CLI's input contracts. No connection or deployment required."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
DRAFT = "https://json-schema.org/draft/2020-12/schema"


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def reflected(skill, configuration):
    command = ["powershell.exe", "-NoProfile", "-NonInteractive", "-File",
               str(ROOT/"build/read-cli-models.ps1"), "-Skill", skill,
               "-Configuration", configuration]
    names = json.loads(subprocess.check_output(command, timeout=90).decode("utf-8-sig"))
    classes = names["models"]
    for key, definition in classes.items():
        # A web component package may have extra metadata understood only by K2.
        if key != "ComponentManifest":
            definition["additionalProperties"] = False
        if "required" in definition:
            definition["required"].sort()
    return {"$ref":"#/$defs/"+names["root"], "$defs":classes}


def rebuild(entry,configuration):
    """Rebuild exactly the CLI assemblies that supply manifest types."""
    if Path(entry["versionCommand"]["path"]).suffix==".exe":
        subprocess.run(["pwsh","-NoProfile","-NonInteractive","-File",
                        str(ROOT/entry["buildScript"]),"-Configuration",configuration],
                       cwd=ROOT, check=True)


def infer(examples):
    # For scripts reading dynamic PowerShell objects, infer optional shapes from
    # all shipped examples. Required inputs and constraints belong to the reader.
    examples = [x for x in examples if x is not None]
    if len({type(x) for x in examples})!=1:
        return {}
    first = examples[0]
    if isinstance(first, dict):
        fields = sorted(set().union(*(x.keys() for x in examples)))
        return {"type":"object","properties":{k:infer([x[k] for x in examples if k in x]) for k in fields}}
    if isinstance(first, list):
        return {"type":"array","items":infer([v for items in examples for v in items])}
    return {"type":{str:"string", bool:"boolean", int:"integer", float:"number"}[type(first)]}


def merge(base, additions):
    for key,value in additions.items():
        if isinstance(value,dict) and isinstance(base.get(key),dict):
            merge(base[key],value)
        else:
            base[key]=value


def bind_constants(node,lines):
    """Read literal bounds and enums used by PowerShell validators. Never load or run the scripts."""
    if isinstance(node,list):
        return [bind_constants(v,lines) for v in node]
    if isinstance(node,dict):
        if "$ps" not in node:
            return {k:bind_constants(v,lines) for k,v in node.items()}
        key=node["$ps"]
        if len(node)!=1 or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*",key):
            raise ValueError("Expected a literal PowerShell variable name")
        match=re.compile(r"^\s*\$"+key+r"\s*=\s*(.*?)\s*$",re.I)
        found=[m[1] for line in lines if (m:=match.fullmatch(line))]
        if len(found)==1:
            literal=found[0]
            if re.fullmatch(r"[0-9]+",literal):
                return int(literal)
            if re.fullmatch(r'@\(\s*"[A-Za-z0-9_-]+"(?:\s*,\s*"[A-Za-z0-9_-]+")*\s*\)',literal):
                return json.loads("["+literal[2:-1]+"]")
        raise ValueError(f"Use one integer or literal string-array assignment for ${key}.")
    return node


def check_reader(path, schema, bindings):
    """Reject a new literal read missing from an explicitly bound script input."""
    args=["pwsh","-NoProfile","-NonInteractive","-File",str(ROOT/"build/read-ps-fields.ps1"),
          "-Path",str(path.resolve())]
    accesses=json.loads(subprocess.check_output(args,timeout=60))
    if not bindings or set(bindings)-{"get","members"}:
        raise ValueError(f"{path.name}: expected get or members bindings")
    declared={(kind,key.casefold()):value for kind,group in bindings.items() for key,value in group.items()}
    seen=set()
    for item in accesses:
        source=(item["kind"],item["variable"].casefold())
        if source not in declared:
            continue
        seen.add(source)
        destinations=declared[source]
        for prefix in destinations if isinstance(destinations,list) else [destinations]:
            cursor=schema
            location=(prefix+"." if prefix else "")+item["field"]
            for key in location.split("."):
                if cursor.get("type")=="array":
                    cursor=cursor["items"]
                if "$ref" in cursor:
                    cursor=schema["$defs"][cursor["$ref"].split("/")[-1]]
                properties=cursor.get("properties",{})
                if key not in properties:
                    raise ValueError(f"{path.name}:{item['line']} reads {location}. Update its template or @schema declaration.")
                cursor=properties[key]
    if missing:=declared.keys()-seen:
        raise ValueError(f"{path.name}: no matching input reads for {sorted(missing)}")


def declarations(folder):
    for path in sorted((folder/"scripts").glob("*.ps1")):
        lines = path.read_text(encoding="utf-8-sig").splitlines()
        directives = [x.removeprefix("# @schema ") for x in lines if x.startswith("# @schema ")]
        if not directives:
            continue
        name,*templates = directives[0].split()
        yield path,lines,name,templates,directives[1:]


def scripts(folder):
    for path,lines,name,templates,patches in declarations(folder):
        schema = infer([read(folder/"assets"/n) for n in templates])
        for detail in patches:
            merge(schema, bind_constants(json.loads(detail),lines))
        for line in lines:
            if line.startswith("# @schema-read "):
                check_reader(path,schema,json.loads(line.removeprefix("# @schema-read ")))
        yield name,schema


def catalog(entries):
    """Discover command owners without building or loading other CLIs."""
    owners={}
    for skill,entry in entries.items():
        if not re.fullmatch(r"k2-[a-z][a-z0-9-]*",skill):
            raise ValueError("Invalid skill owner "+skill)
        exe=Path(entry["versionCommand"]["path"])
        commands=[exe.stem] if exe.suffix==".exe" else []
        commands.extend(item[2] for item in declarations(ROOT/"skills"/skill))
        for name in commands:
            if not re.fullmatch(r"[a-z][a-z0-9-]*",name) or name in owners:
                raise ValueError("Invalid or duplicate CLI name "+name)
            owners[name]=skill
    return owners


def synchronize(path,text,write):
    if path.is_file() and path.read_text(encoding="utf-8-sig")==text:
        return True
    if not write:
        print("Stale schema or catalog",path.relative_to(ROOT),file=sys.stderr)
        return False
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_text(text,encoding="utf-8",newline="\n")
    print("Generated",path.relative_to(ROOT))
    return True


def check_shape(value,definitions):
    """Fail closed when the exporter encounters a dangling or unsupported reference."""
    if isinstance(value,list):
        for child in value:
            check_shape(child,definitions)
    if isinstance(value,dict):
        if "$ref" in value:
            ref=value["$ref"]
            if not ref.startswith("#/$defs/") or ref[8:] not in definitions:
                raise ValueError("Missing local definition "+ref)
        if isinstance(value.get("required"),list):
            missing=set(value["required"])-value.get("properties",{}).keys()
            if missing:
                raise ValueError("Required fields missing from contract "+str(sorted(missing)))
        for child in value.values():
            check_shape(child,definitions)


def compact(value):
    return json.dumps(value,ensure_ascii=False,sort_keys=True,separators=(",",":"))


def render(command,schema):
    # Keep each short type on one searchable line. Wrap long models at member
    # boundaries for agents that truncate lines. Every reference is local.
    def emit(value,level):
        encoded=compact(value)
        if len(encoded)<1550 or not isinstance(value,dict):
            return encoded
        space="  "*level
        return "{\n"+",\n".join(space+"  "+compact(k)+": "+emit(value[k],level+1)
                                for k in sorted(value))+"\n"+space+"}"
    meta={"$schema":DRAFT,"title":command+" manifest",
          "$comment":"Generated by build/generate-cli-schemas.py. Run the CLI to validate dependencies, rights and behavior."}
    return "{\n"+",\n".join("  "+compact(k)+": "+emit(v,1) for k,v in {**meta,**schema}.items())+"\n}\n"


def generate(entry,configuration):
    skill=entry["name"]
    folder=ROOT/"skills"/skill
    command=Path(entry["versionCommand"]["path"])
    if command.suffix==".exe":
        yield command.stem,reflected(skill,configuration)
    yield from scripts(folder)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    mode=parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--write",action="store_true",help="Regenerate after rebuilding the affected CLI.")
    mode.add_argument("--check",action="store_true",help="Fail on drift, missing or orphaned contracts.")
    parser.add_argument("--configuration",choices=("Debug","Release"),default="Release")
    parser.add_argument("--build",action="store_true",help="Compile the selected .NET CLIs before reflecting their input types.")
    parser.add_argument("--skill",action="append")
    args=parser.parse_args()
    release=read(ROOT/"release/skills.json")["skills"]
    entries={e["name"]:e for e in release}
    if len(release)!=len(entries):
        raise ValueError("Duplicate release skill name")
    for skill in args.skill or ():
        if skill not in entries:
            parser.error("Unknown skill "+skill)
    owners=catalog(entries)
    failed=False
    for skill in args.skill or entries:
        if args.build:
            rebuild(entries[skill],args.configuration)
        folder=ROOT/"skills"/skill/"assets/schemas"
        extras=set(folder.glob("*.schema.json"))
        generated=set()
        for name,schema in generate(entries[skill],args.configuration):
            check_shape(schema,schema.get("$defs",{}))
            if owners.get(name)!=skill or name in generated:
                raise ValueError("Invalid or duplicate manifest "+name)
            generated.add(name)
            path=folder/(name+".schema.json")
            extras.discard(path)
            if not synchronize(path,render(name,schema),args.write):
                failed=True
        if extras or not generated:
            print("Review schema inventory for",skill,sorted(f.name for f in extras),file=sys.stderr)
            failed=True
    # Check the shared index even on a single-skill build. Package selection
    # must never silently put the wrong contract behind an existing name.
    if "k2-builder" in entries:
        index=ROOT/"skills/k2-builder/assets/schemas/catalog.json"
        if not synchronize(index,json.dumps(owners,sort_keys=True,indent=2)+"\n",args.write):
            failed=True
    return int(failed)


if __name__=="__main__":
    sys.exit(main())
