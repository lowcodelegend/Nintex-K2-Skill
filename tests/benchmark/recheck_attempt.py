"""Revalidate one sealed expense attempt offline. No agent, scores or deployment."""
import argparse
import json
from pathlib import Path
import sys

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"benchmark"/"runner"))

import author
import validate
import work


def correction_changes(before,after):
    """Classify edits without treating reordered mappings as proof of equivalent behavior."""
    diff=dict(byte_identical=0,added=[],removed=[],format_only=[],key_order=[],changed=[],unclassified=0)
    # Keep numeric spellings exact. Python otherwise equates True and 1, and
    # two distinct decimal amounts may round to the same binary float.
    def number(value):
        return ("number",value)
    def shape(text,ordered):
        return json.loads(text,parse_int=number,parse_float=number,object_pairs_hook=tuple if ordered else dict)
    for name in sorted(before.keys()|after.keys()):
        if before.get(name)==after.get(name):
            diff["byte_identical"]+=1
        elif not work.source_name(name):
            diff["unclassified"]+=1
        elif name not in before or name not in after:
            diff["added" if name in after else "removed"].append(name)
        else:
            try:
                a,b=(raw[name].decode("utf-8-sig") for raw in (before,after))
                # Enforce the runner's duplicate-key, depth and number checks first.
                work.strict(a)
                work.strict(b)
                if shape(a,True)==shape(b,True):
                    diff["format_only"].append(name)
                elif shape(a,False)==shape(b,False):
                    diff["key_order"].append(name)
                else:
                    diff["changed"].append(name)
            except (ValueError,RecursionError):
                diff["unclassified"]+=1
    return diff


def recheck(code,stage,attempt,*,home=work.HOME,skills=work.ROOT/"skills"):
    if stage not in work.TASKS or type(attempt) is not int or not 1<=attempt<=3:
        raise ValueError("Use a known task and attempt 1 to 3.")
    base=work.plain(work.private(home)/"runs"/work.code_for(code))
    run,_,receipts=author.verify(base)
    row=next((r for r in receipts if r["stage"]==stage and r["attempt"]==attempt),None)
    if row is None or row["status"] not in {"invalid","passed"}:
        raise ValueError("Choose a recorded attempt with completed validation.")
    name=f"{list(work.TASKS).index(stage)+1}-{stage}-{attempt}"
    raw=work.files(base/name/"files")
    if author.digest_files(raw)!=row["source"]:
        raise ValueError("Attempt files changed since verification.")
    changes=None
    if attempt>1:
        prior_name=f"{list(work.TASKS).index(stage)+1}-{stage}-{attempt-1}"
        before=work.files(base/prior_name/"files")
        if author.digest_files(before)!=row["prior"]:
            raise ValueError("Prior attempt files changed since verification.")
        changes=correction_changes(before,raw)
    # Use the operator's trusted build only. Do not load tools or paths from a run.
    skills=work.plain(Path(skills).absolute())
    tools=work.toolchain(skills)
    current=validate.validate(raw,code,stage,skills)
    prior=[e for e in row["errors"] if not e.startswith("OpenCode reached the ")]
    return dict(unscored=True,code=code,stage=stage,attempt=attempt,recorded_status=row["status"],
                seconds=row["client"]["seconds"],usage=row["client"].get("usage"),correction_changes=changes,
                step_limit=bool(row["client"].get("stepLimit")),source=work.fingerprint(row["source"]),
                original_tools=run["tools"],current_tools=tools,original_runner=run["version"],
                current_runner=author.protocol_id(),original_count=len(prior),current_count=len(current),
                removed=[e for e in prior if e not in current],
                added=[e for e in current if e not in prior],
                unchanged=[e for e in current if e in prior])


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("code")
    parser.add_argument("stage",choices=work.TASKS)
    parser.add_argument("attempt",type=int,choices=(1,2,3))
    parser.add_argument("--home",type=Path,default=work.HOME,help="Private benchmark root containing runs/")
    parser.add_argument("--skills",type=Path,default=work.ROOT/"skills",help="Trusted built or installed skills")
    args=parser.parse_args()
    try:
        result=recheck(**vars(args))
    except (ValueError,OSError,RuntimeError) as exc:
        parser.error(str(exc))
    print(json.dumps(result,ensure_ascii=True,indent=2))


if __name__=="__main__":
    main()
