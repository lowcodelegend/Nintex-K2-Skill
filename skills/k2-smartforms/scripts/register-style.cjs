'use strict';
const path=require('node:path');
const {journey,json,check,wait,until}=require('./RuntimeChecks.cjs');
const {fit,appearance,projectBadge}=require('./WorkspaceChecks.cjs');
const {has,list,navigate}=require('./RegisterList.cjs');
journey(async x=>{
 const {as,spec,code,contract,step,mark,dir,folder}=x;
 check(contract.kind==='register'&&spec.application.styleProfile===code+'.Workspace','Expected the register profile.');
 const owner=await as('owner'),name=code+'.Home',title=contract.samples.saved;
 const home=await owner.open(name);
 const waitForRow=async t=>until(()=>has(list(t),title),'Missing saved record');
 await waitForRow(home);
 step('check active profile');
 await appearance(x,home,false);
 const summary=home.locator('.view').filter({has:home.locator('[name="List section label"]')}).first();
 const grouped=spec.application.views.find(v=>v.name===code+'.Group totals');
 const buttons=spec.application.views.find(v=>v.projectTitle).projectLinks;
 if(grouped){
  check(await has(summary,grouped.listSettings.toolbarLabel)&&!await summary.locator('.grid-header:visible,.filterContainer:visible').count(),
    'Missing summary or duplicate heading');
  check(Boolean(await summary.locator('.grid-paging-control:visible').count())===grouped.listSettings.paging,'Summary paging mismatch');
 }
 const auditControls=async (page,scope,width)=>{
  const metrics=await scope.evaluate(el=>{
   const controls=[...el.querySelectorAll('.grid-footer .toolbar-button,.grid-toolbar a,.grid-toolbars .toolbar-button,.grid-toolbars input,.grid-toolbars .searchDdl,.grid-footer input')].filter(e=>e.offsetWidth);
   const bounds=controls.map(e=>e.getBoundingClientRect()),box=el.getBoundingClientRect();
   const cut=bounds.filter(r=>r.left<Math.max(0,box.left)-1||r.right>Math.min(innerWidth,box.right)+1||r.width<23);
   const pages=controls.filter(e=>e.classList.contains('paging-right')||e.classList.contains('paging-first')||e.classList.contains('paging-left')).map(e=>e.getBoundingClientRect());
   return {controls:controls.length,cut:cut.length,pages:pages.length,
     usable:pages.every(r=>r.width>=32&&r.height>=32&&Math.abs(r.top-pages[0].top)<2)};
  });
  check(metrics.controls>=4&&metrics.cut===0&&metrics.pages>=3&&metrics.usable,'Clipped list control or split pager at '+width+'px: '+JSON.stringify(metrics));
  return metrics;
 };
 for(const width of [1366,768,375]){
  const audit=await fit(home,width,true,true);
  const metrics=await auditControls(home,list(home),width);
  await home.screenshot({path:path.join(folder,'style-register-'+width+'.png'),scale:'css'});
  mark('styled register at '+width+'px',{...audit,...metrics});
 }
 if(buttons?.['Saved filters']){
  step('styled filter and quick search');
  await navigate(home,owner,'Saved filters',code+'.Filters');
  await appearance(x,home,false);await waitForRow(home);
  const v=list(home),q=v.locator('[id$="_quickSearchTxt"]:visible');
  for(const width of [1366,768,375,320]){
   await home.setViewportSize({width,height:875});await wait(520);
   const audit=await auditControls(home,v,width);
   audit.badgeLines=await projectBadge(home);
   if(width===375){
    const result=await v.locator('.grid-body').evaluate(body=>{
     const header=[...body.querySelectorAll('.grid-column-header-table tr:first-child > td')];
     const row=[...body.querySelectorAll('.grid-content-table tr:first-child > td')];
     if(header.length<4)return 'compact';
     if(header.length!==row.length||body.clientWidth>=body.scrollWidth)return 'squeezed';
     for(const pos of [0,body.scrollWidth]){
      body.scrollLeft=pos;
      if(header.some((e,i)=>Math.abs(e.getBoundingClientRect().left-row[i].getBoundingClientRect().left)>1 ||
        e.clientWidth<70||Math.abs(e.offsetWidth-row[i].offsetWidth)>1))return 'misaligned';
     }
     if(body.scrollLeft<1)return 'unreachable';
     body.scrollLeft=0;
     return 'aligned';
    });
    check(['compact','aligned'].includes(result),'Wide grid headers or cell scroll failed: '+result);
    mark('column and cell alignment',{result});
   }
   await q.scrollIntoViewIfNeeded();
   if(width!==768)await home.screenshot({path:path.join(folder,'style-filters-'+width+'.png'),scale:'css'});
   mark('saved filter bar at '+width+'px',audit);
  }
  await q.focus();await q.fill('Missing row');await q.press('Enter');
  await until(()=>has(v,'No items to display'),'Unexpected item after unsuccessful search');
  await q.fill('');await q.press('Enter');await waitForRow(home);
  await q.focus();await q.press('Tab');
  const focus=await home.evaluate(()=>{
   const active=document.activeElement,cs=getComputedStyle(active);
   return {inList:!!active.closest('.grid-toolbars'),outline:cs.outlineStyle,visible:parseFloat(cs.outlineWidth)>=2};
  });
  check(focus.inList&&focus.visible&&focus.outline!=='none','Filter action missing keyboard focus');
  await home.emulateMedia({forcedColors:'active'});
  await auditControls(home,v,320);
  await home.emulateMedia({forcedColors:'none'});
  mark('empty query, reset, keyboard focus and forced colours');
 }
 const peer=await as('peer');
 const p=await peer.open(name);
 const profile=json(path.join(dir,'style','profile.json'));
 const url=profile.hosting.baseUrl+'/'+profile.styleProfile.files.find(o=>o.type==='js').target;
 let blocked=0;
 await p.route(u=>u.origin+u.pathname===url,route=>{blocked++;return route.abort('blockedbyclient')});
 await p.reload({waitUntil:'domcontentloaded'});await waitForRow(p);await peer.verify(p);
 check(blocked===1&&!await p.locator('[data-k2-workspace]').count(),'Failed to isolate the custom script');
 await list(p).getByText(title,{exact:true}).click();
 await until(async()=>await p.locator('[name="Title Text Box"]:visible').inputValue()===title,'Editor requires the profile script');
 mark('native list and edit binding without the profile script');
}).catch(()=>{console.error('Unable to start the register profile test.');process.exitCode=1});
