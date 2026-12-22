"""Count active K2 skill documents with o200k_base. Python 3.10+, pip install tiktoken."""
import argparse
import json
import re
import sys
from pathlib import Path

try:
    import tiktoken
except ImportError:
    sys.path.insert(0, str(Path.home()/'.cache'/'k2-token-meter'))
    import tiktoken

ROOT = Path(__file__).resolve().parents[1]
ENC = tiktoken.get_encoding('o200k_base')
APP = ['builder','sql-smartobjects','smartforms','workflows','style-profiles','smartforms-web-components']
BUDGET = dict(core=8000, app=5000, largest_reference=2000, recipe=800)

def count(path):
    return len(ENC.encode_ordinary(path.read_text(encoding='utf-8-sig')))

def measure(root):
    rows = {}
    for file in sorted(root.glob('k2-*/SKILL.md')):
        folder = file.parent
        refs = {p.relative_to(folder).as_posix():count(p) for p in sorted((folder/'references').rglob('*.md'))}
        contracts={p.relative_to(folder).as_posix():count(p) for p in sorted((folder/'assets'/'schemas').glob('*.schema.json'))}
        rows[folder.name] = dict(core=count(file),references=sum(refs.values()),documents=refs,
                                 schemas=sum(contracts.values()),contracts=contracts)
    return rows

def check(root,rows):
    errors = []
    expected = {s['name'] for s in json.loads((ROOT/'release/skills.json').read_text(encoding='utf-8-sig'))['skills']}
    if expected != set(rows):
        errors.append('Unexpected or missing skills: '+str(sorted(expected ^ set(rows))))
    for name,row in rows.items():
        folder = root/name
        if not row['core']:
            errors.append(f'{name}: empty SKILL.md')
        graph = {}
        for item in ['SKILL.md',*row['documents']]:
            graph[item] = set()
            path = folder/item
            text = path.read_text(encoding='utf-8-sig')
            if len(re.findall(r'^~~~|^' + chr(96)*3,text,re.M)) % 2:
                errors.append(f'{path}: unbalanced fence')
            for link in re.findall(r'\]\(([^() #]+)(?:#[^)]*)?\)',text):
                if ':' in link:
                    continue
                target = (path.parent/link).resolve()
                if not target.exists():
                    errors.append(f'{path}: missing {link}')
                elif target.is_relative_to(folder.resolve()):
                    key = target.relative_to(folder.resolve()).as_posix()
                    if key in row['documents']:
                        graph[item].add(key)
        todo = ['SKILL.md']
        reached = set()
        while todo:
            item = todo.pop()
            if item not in reached:
                reached.add(item)
                todo.extend(graph[item])
        for item in set(graph)-reached:
            errors.append(f'{name}: unreachable {item}')
    return errors

def estimate(root, entries):
    """A selected set of documents, independent of whether an agent actually reads them."""
    paths = {}
    base = root.resolve()
    for item in entries:
        path = (root/item).resolve()
        if not path.is_relative_to(base):
            raise ValueError(f'Choose a path in the skills directory: {item}')
        if path.is_dir():
            path = (path/'SKILL.md').resolve()
        if not path.is_file() or not path.is_relative_to(base) or path.suffix.lower() not in {'.md','.json','.yaml'}:
            raise ValueError(f'Expected a skill name or Markdown, JSON or YAML file: {item}')
        relative = path.relative_to(base).as_posix()
        if relative not in paths:
            paths[relative] = count(path)
    return dict(files=paths, total=sum(paths.values()))

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--root',type=Path,default=ROOT/'skills')
    p.add_argument('--check',action='store_true')
    p.add_argument('--json',type=Path)
    p.add_argument('--include',action='append',metavar='SKILL-OR-DOC',default=[],
                   help='Count a chosen reading set. Repeat for each skill or relative document. Each file counts once.')
    p.add_argument('--trials',action='store_true',help='Show illustrative document sets for the three Builder trials.')
    args=p.parse_args()
    rows=measure(args.root)
    if not rows:
        p.error('No K2 skills found')
    docs={k+'/'+f:v for k,r in rows.items() for f,v in r['documents'].items()}
    totals=dict(core=sum(r['core'] for r in rows.values()),
                schemas=sum(r['schemas'] for r in rows.values()),
                app=sum(rows.get('k2-'+k,{}).get('core',0) for k in APP),
                references=sum(docs.values()),largest_reference=max(docs.values(),default=0),
                recipe=docs.get('k2-builder/references/service-case.md',0))
    print('Skill                              Core   Refs  Schemas')
    for k,r in rows.items():
        print(f"{k:32} {r['core']:6} {r['references']:6} {r['schemas']:8}")
    print('o200k_base',totals)
    groups = {}
    if args.include:
        try:
            groups['selected'] = estimate(args.root,args.include)
        except ValueError as error:
            p.error(str(error))
    if args.trials:
        common = ['k2-builder','k2-builder/references/benchmarks.md','k2-builder/references/composition.md',
                  'k2-smartforms/references/saved-sign-in.md']
        for kind,source in [('register','equipment'), ('expense','expense-desk'), ('investigation','investigation-desk')]:
            groups[kind] = estimate(args.root,common+[f'k2-builder/assets/patterns/{source}.json'])
    if groups:
        print('Selected documents only. Excludes chat, dynamic skill discovery, commands and tool results.')
        for name,group in groups.items():
            print(f"{name:15} {group['total']:6} tokens across {len(group['files'])} files")
    if args.json:
        args.json.write_text(json.dumps(dict(encoding=ENC.name,budget=BUDGET,totals=totals,skills=rows,sets=groups),indent=2)+'\n',encoding='utf8')
    if args.check:
        errors=check(args.root,rows)
        if not totals['recipe']:
            errors.append('Missing service-case.md')
        errors.extend(f'{k} exceeds {v}' for k,v in BUDGET.items() if totals[k]>v)
        errors.extend(f'{f}: {v} tokens' for f,v in docs.items() if v>BUDGET['largest_reference'])
        if errors:
            sys.exit('\n'.join(errors))
        print('Budget and local Markdown checks passed.')

if __name__=='__main__':
    main()
