"""Render a portable, local acceptance report from the joint review. Python 3.10+.

Only explicitly reviewed PNGs and business prompts are embedded. Keep all raw
run directories, identity maps and technical logs outside the report.
"""
import argparse
import base64
import hashlib
import json
import re
from collections import Counter
from datetime import datetime
from html import escape
from pathlib import Path
from urllib.parse import urlsplit

NAMES = {'register': 'Shared register', 'expense': 'Expense claims', 'investigation': 'Investigations'}
PHASES = ['Project boundaries', 'Discovery', 'Data and queries', 'Forms and Views', 'Dashboards',
          'Business features', 'Workflow and stages', 'Release and isolation']
SCREENSHOTS = {
    'register': ('List search and navigation', 'Shared list, keyboard filters and native edit controls'),
    'expense': ('Spending by status', 'Claim metrics, Dynamic Chart and equivalent list'),
    'investigation': ('Work schedule', 'Case schedule with enhanced Gantt and native fallback'),
}


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def h(item):
    return escape(str(item), quote=True)


def screenshot(directory, kind):
    if not directory:
        return ''
    file = directory / (kind+'.png')
    if not file.is_file() or file.is_symlink() or not file.resolve().is_relative_to(directory.resolve()):
        raise ValueError('Select the reviewed screenshots folder.')
    binary = file.read_bytes()
    if not binary.startswith(b'\x89PNG\r\n\x1a\n') or len(binary)>5000000:
        raise ValueError('Use a PNG capture under five megabytes.')
    label, alt = SCREENSHOTS[kind]
    data = base64.b64encode(binary).decode('ascii')
    return (f'<figure><button class="zoom" type="button" aria-label="Enlarge {label}"><img width="1366" alt="{alt}" src="data:image/png;base64,{data}"></button>'
            f'<figcaption>{label}</figcaption></figure>')


def business_prompt(directory, app):
    if not directory:
        return ''
    file = directory / (app['kind']+'.md')
    if not file.is_file() or file.is_symlink() or not file.resolve().is_relative_to(directory.resolve()):
        raise ValueError('Select a folder of reviewed prompts.')
    binary = file.read_bytes()
    if len(binary)>10000 or hashlib.sha256(binary).hexdigest().upper()!=app['promptSha256']:
        raise ValueError('Copy the original, reviewed business prompt without changes.')
    message = h(binary.decode('utf-8-sig').strip())
    return ('<details class="request"><summary>Read the prompt</summary>'
            f'<p>{message}</p></details>')


def render(report, output, screens=None, runtime=None, prompts=None):
    if runtime:
        u = urlsplit(runtime)
        if (u.scheme!='https' or not u.hostname or u.username is not None or u.password is not None
                or u.query or u.fragment or u.path.rstrip('/')!='/Runtime'
                or not re.fullmatch(r'[a-zA-Z0-9.-]+(?::[0-9]{1,5})?', u.netloc)):
            raise ValueError('Supply the plain HTTPS Runtime base URL.')
    if not re.fullmatch('[0-9a-f]{40}', report['revision']):
        raise ValueError('Missing release identity.')
    apps = report['runs']
    if len(apps)!=3 or set(r['kind'] for r in apps)!=set(NAMES):
        raise ValueError('The joint review must cover three projects.')
    apps = sorted(apps, key=lambda a: list(NAMES).index(a['kind']))
    headers, rows, gallery, details = [], [], [], []
    table = Counter()
    for app in apps:
        kind = app['kind']
        code = app['code']
        if not re.fullmatch('[A-Z]{3,4}', code):
            raise ValueError('Invalid project code.')
        count = len(app['findings'])
        simulation = sum(f['boundary']=='simulation' for f in app['findings'])
        live = count-simulation
        start = datetime.fromisoformat(app['started'].replace('Z','+00:00'))
        end = datetime.fromisoformat(app['finished'].replace('Z','+00:00'))
        minutes, sec = divmod(round((end-start).total_seconds()),60)
        action = 'Retired' if app['retired'] else 'Retained'
        if runtime and not app['retired']:
            action=f'<a href="{h(runtime.rstrip("/"))}/Form/{code}.Home/">Open demo ↗</a>'
        headers.append(f'<th>{h(NAMES[kind])}</th>')
        summary=f'{live} local groups' + (f' + {simulation} simulated' if simulation else '')
        checks = app.get('checks')
        corroboration = ''
        if checks:
            description = (f"{int(checks['storeChecks'])} {h(checks['storeType'])}"
                           f" · {int(checks['receipts'])} browser logs")
            if kind!='register':
                description += (f"<br>{int(checks['instances'])} workflows"
                                f" · {int(checks['deniedMethods'])} method denials")
            corroboration = f'<p>{description}</p>'
        gallery.append(f'<article><small>{code} &nbsp; / &nbsp; {action}</small><h3>{NAMES[kind]}</h3>'
                       f'<p>{summary}</p>{corroboration}<p>{minutes}m {sec:02d}s · {int(app["steps"])} steps · {int(app["questions"])} questions</p>'
                       f'{screenshot(screens,kind)}{business_prompt(prompts,app)}</article>')
        for w in app['waves']:
            contrast=w['sampleMinimum']
            sample='—' if contrast is None else f'{float(contrast):.2f} ({h(w["contrastAcceptance"])})'
            rows.append(f'<tr><th>{code}</th><td>{h(w["name"])}</td><td>{int(w["definitions"])}</td>'
                        f'<td>{int(w["editorForms"])}</td><td>{int(w["editorViewInstances"])}</td>'
                        f'<td>{int(w["editorEvents"])}</td><td>{int(w["designerChanges"])} / {int(w["designerNodes"])}</td>'
                        f'<td>{sample}</td></tr>')
        for finding in sorted(app['findings'],key=lambda item:item['phase']):
            phase = int(finding['phase'])
            external = finding['boundary']=='simulation'
            table[phase,kind,external]+=1
            label='<em>Simulation</em> ' if external else ''
            events=''.join(f'<li>{h(v)}</li>' for v in finding['checks'])
            details.append(f'<details data-kind="{kind}" data-phase="{phase}" data-boundary="{h(finding["boundary"])}">'
                           f'<summary><span>{code} · {phase}</span> {label}{h(finding["feature"])}</summary>'
                           f'<ul>{events}</ul><p>Browser receipt <code>{h(finding["browser"])}</code></p>'
                           f'<p>Supporting records <code>{h(finding["corroboration"])}</code></p></details>')
    matrix, options = [], []
    for number,name in enumerate(PHASES,1):
        cells=[]
        for kind in NAMES:
            local, simulated=table[number,kind,False],table[number,kind,True]
            text=str(local) if local else '—'
            if simulated: text+=f' + {simulated} simulated'
            if local+simulated:
                label=h(f"Show {NAMES[kind]}, {name}")
                text=(f'<button type="button" class="jump" data-kind="{kind}" data-phase="{number}" '
                      f'aria-label="{label}, {text}">{text}</button>')
            cells.append(f'<td>{text}</td>')
        matrix.append(f'<tr><th scope="row">{number}. {name}</th>{"".join(cells)}</tr>')
        options.append(f'<option value="{number}">{number}. {name}</option>')
    kinds=''.join(f'<option value="{key}">{value}</option>' for key,value in NAMES.items())
    versions=' · '.join(f'{h(k)} {h(v)}' for k,v in sorted(report['versions'].items()))
    local=sum(value for (_,_,sim),value in table.items() if not sim)
    simulated=len(details)-local
    maintenance=[app['code'] for app in apps if app.get('infrastructureEvents')]
    earlier=report.get('interrupted') or []
    attempts=''
    if earlier:
        first=sum(not any(previous['kind']==kind for previous in earlier) for kind in NAMES)
        previous_rows=''.join(f"<li>{h(item['code'])} · {NAMES[item['kind']]} · last completed step "
                              f"{h(item['lastWave'])} / {h(item['lastComplete'])} · retired</li>" for item in earlier)
        attempts=(f'<section class="panel"><h2>Attempt history</h2><p class="sub">'
                  f'{first} of 3 prompts passed on the first attempt. Three builds qualified across {3+len(earlier)} starts. '
                  'Each interrupted attempt used the same prompt and release as its replacement. '
                  'The evidence totals below exclude these earlier attempts.</p>'
                  f'<ul>{previous_rows}</ul></section>')
    if maintenance:
        attempts+=('<section class="panel"><h2>Infrastructure assistance</h2>'
                   f'<p>{h(", ".join(maintenance))} needed an IIS working-set trim while SQL waited for memory. '
                   'The same worker and test process continued. The operator received no implementation help. '
                   'This run required host assistance and cannot demonstrate unattended operation.</p></section>')
    blocks={'ATTEMPTS':attempts,'TITLE':h(report['suite']), 'REVISION':h(report['revision']), 'GALLERY':''.join(gallery),
            'LOCAL':str(local), 'SIM':str(simulated), 'HEADINGS':''.join(headers), 'MATRIX':''.join(matrix),
            'OPTIONS':''.join(options),'KINDS':kinds,'FEATURES':''.join(details),'WAVES':''.join(rows),'VERSIONS':versions}
    html=re.sub(r'@@([A-Z]+)@@',lambda m:blocks[m[1]],TEMPLATE)
    with output.open('x',encoding='utf-8') as stream:
        stream.write(html)

TEMPLATE="""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>K2 skills @@TITLE@@ · Acceptance report</title>
<style>
*{box-sizing:border-box}
:root{font:16px/1.55 "Segoe UI",system-ui,sans-serif;color:#163049;background:#f2f6f8;--ink:#0a293e;--green:#086657;--edge:#d4e1e6}
body,h1,h2,h3,p,figure{margin:0}
header{background:linear-gradient(115deg,#082339,#113b4d 70%,#064f54);color:white;border-bottom:5px solid #58c2a9}
.wrap,main{width:min(1160px,92vw);margin:auto}
.wrap{padding:3.25rem 0;display:flex;gap:2rem;flex-wrap:wrap;align-items:end;justify-content:space-between}
h1,h2,h3{color:var(--ink);font-weight:670;letter-spacing:-.025em;line-height:1.22}
h1{color:white;font-size:clamp(2rem,5vw,3.45rem);margin:.45rem 0 .65rem}
h2{font-size:1.55rem}h3{font-size:1.25rem;margin:.35rem 0 .6rem}
small,.tag{font-size:.79rem;letter-spacing:.06em;font-weight:650;color:var(--green)}
header small{color:#9debdc;letter-spacing:.16em}header p{color:#d6e9ec}
.counts{display:flex;gap:1.5rem;color:#d6e9ec}.counts b{display:block;color:white;font-size:2.35rem;line-height:1.2}
main{padding:2rem 0 3rem}
section{margin:0 0 2rem}
.panel,article,details{border:1px solid var(--edge);background:white;border-radius:12px}
.panel,article{padding:clamp(1rem,2.4vw,1.55rem)}
.gallery{display:grid;grid-template-columns:repeat(3,1fr);gap:1rem}
article{min-width:0}article p,figcaption, .sub,details p,footer{color:#465c6d}
article p,figcaption,.sub,footer{font-size:.9rem}.sub{margin:.6rem 0 1.15rem}
figure{margin-top:1.15rem}img{width:100%;height:auto;display:block;border:1px solid var(--edge);border-radius:6px}
figcaption{margin-top:.4rem}
a{color:#075e65;text-underline-offset:.18rem}
:focus-visible{outline:3px solid #b75708;outline-offset:3px}
.scroll{overflow:auto}
table{width:100%;border-collapse:collapse;text-align:left;font-variant-numeric:tabular-nums;white-space:nowrap}
td,th{font-size:.9rem;padding:.7rem;border-bottom:1px solid var(--edge)}
thead{background:#e7f3f2;color:#174b50}
th{font-weight:640}
tbody tr:hover{background:#f4fbfb}
.tools{display:grid;grid-template-columns:2fr repeat(3,1.35fr) auto;gap:.75rem;align-items:end}
select,input,button{padding:.6rem;border-radius:6px;font:inherit;background:white;border:1px solid #77929f;color:inherit;min-width:0;width:100%;height:2.85rem}
label{font-size:.88rem;font-weight:600;min-width:0}label *{margin-top:.3rem;font-weight:400}
button{cursor:pointer;background:var(--green);color:white;font-weight:600;border:0;padding-inline:1.1rem}
button:hover{background:#094e46}
.jump{color:#04554b;background:#e1f4ef;border:0;padding:.25rem .7rem;width:auto;height:auto;min-width:2.3rem}
.jump:hover{color:white}
.request{margin:1rem 0 0}.request p{white-space:pre-wrap;margin:.65rem 0 0;user-select:all}
.zoom,.zoom:hover{padding:0;background:transparent;height:auto;cursor:zoom-in}
dialog{border:0;padding:1rem;border-radius:12px;max-width:94vw;max-height:94vh}dialog::backdrop{background:#082339c9}dialog button{margin:0 0 .7rem}dialog img{width:min(1366px,85vw)}
#count{padding:.8rem 0;color:var(--green);font-weight:600}
details{border-radius:5px;margin:.4rem 0;padding:.8rem .95rem;font-size:.95rem;overflow-wrap:anywhere}
summary{cursor:pointer;font-weight:610;line-height:1.55}summary span{display:inline-block;background:#edf4f9;color:#114c65;min-width:5.2rem;margin-right:.55rem;text-align:center;font-size:.82rem;padding:.16rem;border-radius:5px}
details[open]{border-color:#518884}details p{font-size:.88rem}details ul{padding-left:1.25rem}
em{color:#7b4211;background:#fff1ca;border-radius:4px;padding:.16rem .4rem;font-size:.82rem;font-style:normal}
footer,code{overflow-wrap:anywhere}footer p{margin:.5rem 0}
@media(max-width:880px){.gallery{grid-template-columns:1fr}.tools{grid-template-columns:1fr 1fr}.wrap{padding:2rem 0}.tools button{grid-column:1/-1}}
@media(max-width:530px){.tools{grid-template-columns:1fr}.counts{flex-wrap:wrap;gap:1rem}td,th{padding:.45rem}summary span{display:block;width:5.5rem;margin-bottom:.4rem}}
@media print{body{background:white}.wrap,main{width:100%}header,header *,header p,.counts b{background:white;color:black!important}article,details,tr{break-inside:avoid}.tools{display:none}.scroll{overflow:visible}table{white-space:normal}td,th{font-size:9pt;padding:.3rem}}
</style></head><body>
<header><div class="wrap"><div><small>K2 SKILLS &nbsp; / &nbsp; @@TITLE@@</small>
<h1>Application acceptance</h1>
<p>Three qualifying builds from independent operators on one development server.</p></div>
<div class="counts"><div><b>8</b>phases</div><div><b>@@LOCAL@@</b>local groups</div><div><b>@@SIM@@</b>simulated</div></div></div></header>
<main>
<section class="gallery" aria-label="Applications">@@GALLERY@@</section>
@@ATTEMPTS@@
<section class="panel"><h2>What each app proved</h2>
<p class="sub">Choose a count to inspect the related checks. A dash means that the trial did not cover that phase. Counts can include the same feature tested on multiple waves. They are not a coverage percentage.</p>
<div class="scroll" tabindex="0" role="region" aria-label="Checks by phase and application">
<table><thead><tr><th>Phase</th>@@HEADINGS@@</tr></thead><tbody>@@MATRIX@@</tbody></table></div></section>
<section class="panel"><h2 id="evidence" tabindex="-1">Feature evidence</h2>
<p class="sub">Expand a result to see the browser checks and the supporting artifacts. Raw receipts stay in the private run directories.</p>
<div class="tools"><label>Search<input type="search" id="search" placeholder="Try file, grant or keyboard"></label>
<label>Application<select id="app"><option value="">All apps</option>@@KINDS@@</select></label>
<label>Phase<select id="phase"><option value="">All phases</option>@@OPTIONS@@</select></label>
<label>Boundary<select id="boundary"><option value="">Both</option><option value="local">Local</option><option value="simulation">Simulated</option></select></label>
<button type="button" id="clear">Reset</button></div>
<p role="status" id="count"></p><div id="list">@@FEATURES@@</div></section>
<section class="panel"><h2>Designer and package checks</h2>
<p class="sub">Editor counts include embedded View instances and bound events across each wave. CSS changes are listed against elements sampled in Designer. Native contrast is an observation. Styled checks sample eligible text against solid backgrounds. These checks do not establish WCAG conformance.</p>
<div class="scroll" tabindex="0" role="region" aria-label="Wave checks">
<table><thead><tr><th>App</th><th>Wave</th><th>Definitions</th><th>Forms</th><th>Views</th><th>Events</th><th>CSS changes</th><th>Min. contrast</th></tr></thead>
<tbody>@@WAVES@@</tbody></table></div></section>
<section class="panel"><h2>Scope and limits</h2>
<p class="sub">Local qualification uses two signed-in accounts and independent state checks. The ordinary reviewer covers two expense steps. The test does not establish separation between three distinct decision makers.</p>
<p>Documents use K2 File values in each protected application database. Repository and embedded host tests use simulations. No external messages, live SharePoint uploads, scanning service or promotion to a second environment were tested. Inbox reminders and escalation were triggered deliberately. A background scheduler was outside this trial.</p>
<p class="sub">The package planner checked native definitions and excluded datasets. Database objects, roles, grants, hosted profile files and component registration need a deployment plan for each target.</p></section>
<footer><p>Release source <code>@@REVISION@@</code></p><p>@@VERSIONS@@</p>
<p>Operator independence and the fit to each business request were reviewed separately.</p></footer>
</main>
<dialog aria-label="Enlarged application capture" id="zoom"><button type="button">Close preview</button></dialog>
<script>
const byId=id=>document.getElementById(id), filters=['app','phase','boundary','search'].map(byId);
const results=Array.from(document.querySelectorAll('#list details'));
const modal=byId('zoom');
modal.querySelector('button').addEventListener('click',()=>modal.close());
for(const btn of document.querySelectorAll('.zoom')){
 btn.addEventListener('click',()=>{
   modal.querySelector('img')?.remove();
   modal.append(btn.querySelector('img').cloneNode());
   modal.showModal();
 });
}
function update(){
 const [kind,phase,boundary,search]=filters.map(el=>el.value.trim().toLowerCase());
 let count=0;
 for(const el of results){
   const d=el.dataset;
   el.hidden=!!((kind&&kind!==d.kind)||(phase&&phase!==d.phase)||(boundary&&boundary!==d.boundary)||!el.textContent.toLowerCase().includes(search));
   if(!el.hidden)count++;
 }
 byId('count').textContent=count+' of '+results.length+' evidence groups';
}
for(const b of document.querySelectorAll('button.jump')){
 b.addEventListener('click',()=>{
  filters[0].value=b.dataset.kind;
  filters[1].value=b.dataset.phase;
  filters[2].value=filters[3].value='';
  update();byId('evidence').focus({preventScroll:true});
  byId('evidence').scrollIntoView({block:'start'});
 });
}
for(const el of filters)el.addEventListener('input',update);
byId('clear').addEventListener('click',()=>{
 for(const el of filters)el.value='';
 for(const el of results)el.open=false;
 update();filters[3].focus();
});
update();
</script></body></html>"""


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('review',type=Path)
    parser.add_argument('output',type=Path)
    parser.add_argument('--screens',type=Path,help='Three approved PNG files named register, expense and investigation.')
    parser.add_argument('--prompts',type=Path,help='Optional reviewed copies of the original register, expense and investigation prompts in Markdown.')
    parser.add_argument('--runtime',help='Optional HTTPS Runtime base for the retained case application.')
    args=parser.parse_args()
    render(read(args.review),args.output,args.screens,args.runtime,args.prompts)
