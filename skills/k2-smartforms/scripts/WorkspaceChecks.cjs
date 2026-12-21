'use strict';
const {check,until,wait,json}=require('./RuntimeChecks.cjs');
const path=require('node:path');
async function projectBadge(page){
 const lines=await page.evaluate(()=>{
  const title=document.querySelector('[data-k2-workspace] [data-k2-project-header] [name="dlbApplicationTitle"]');
  if(!title||!title.offsetHeight||title.scrollWidth>title.clientWidth+1)return 0;
  const active=title.closest('[data-k2-workspace]').dataset.k2Workspace;
  const mark=getComputedStyle(title,'::before');
  if(!active||mark.content!=='"'+active+'"'||mark.display==='none')return 0;
  let height=parseFloat(mark.height);
  if(mark.boxSizing==='border-box'){
   for(const key of ['paddingTop','paddingBottom','borderTopWidth','borderBottomWidth'])height-=parseFloat(mark[key]);
  }
  return Math.round(height/parseFloat(mark.lineHeight));
 });
 check(lines===1,'Project badge is missing, split or clipped.');
 return lines;
}
async function fit(page,width,profile,checkChart=false){
 await page.setViewportSize({width,height:870});
 await wait(750);
 // Wait for all visible K2 plots to finish resizing before measuring page overflow.
 if(checkChart&&profile)await until(()=>page.evaluate(()=>Array.from(document.querySelectorAll('.GenericChartContainer')).filter(e=>e.offsetWidth).every(e=>{
   const svg=e.querySelector('svg');
   return svg&&Math.abs(svg.getBoundingClientRect().width-e.getBoundingClientRect().width)<3;
 })),'Chart layout did not settle at '+width+'px',4000);
 const audit=await page.evaluate(inspectChart=>{
  const visible=e=>e&&e.getClientRects().length&&e.offsetWidth&&e.offsetHeight;
  const form=document.querySelector('.runtime-form'),html=document.documentElement;
  const clip=e=>Math.round(e.scrollWidth-e.clientWidth);
  const tiles=[...document.querySelectorAll('.tab-box-tabs > li a')].filter(visible);
  const charts=Array.from(document.querySelectorAll('.GenericChartContainer')).filter(visible);
  const plots=charts.map(c=>c.querySelector('svg'));
  const bounds=tiles.map(e=>e.getBoundingClientRect());
  function luminance(rgb){
   const [r,g,b]=(rgb.match(/\d+/g)||[]).slice(0,3).map(v=>+v/255).map(n=>n<=.04045?n/12.92:Math.pow((n+.055)/1.055,2.4));
   return r*.2126+g*.7152+b*.0722;
  }
  function contrast(e){
   const color=getComputedStyle(e).color;
   let bg='transparent';
   for(let item=e;item;item=item.parentElement){
    const style=getComputedStyle(item);
    if(style.backgroundImage!=='none')return null;
    if(!['transparent','rgba(0, 0, 0, 0)'].includes(style.backgroundColor)){bg=style.backgroundColor;break}
   }
   const a=luminance(color),b=luminance(bg);
   return Math.round(100*(Math.max(a,b)+.05)/(Math.min(a,b)+.05))/100;
  }
  const ratios=[...document.querySelectorAll('.view [data-sf-title],.view [name$=" caption"],.view a.button-primary,.view a.button-quiet,.view a.button-destructive')]
    .filter(visible).filter(e=>!e.closest('.disabled')).map(contrast).filter(v=>v&&Number.isFinite(v));
  return {width:innerWidth,overflow:Math.max(clip(form),clip(html)),tabs:tiles.length,
   offscreen:bounds.filter(r=>r.left< -1||r.right>innerWidth+1).length,
   minimum:ratios.length?Math.min(...ratios):null,sampled:ratios.length,
   chart:inspectChart&&charts.length&&plots.every(Boolean)?{count:charts.length,
     minFont:Math.min(...plots.flatMap(plot=>Array.from(plot.querySelectorAll('text'),e=>parseFloat(getComputedStyle(e).fontSize)))),
     aligned:plots.every((plot,i)=>Math.abs(plot.getBoundingClientRect().width-charts[i].getBoundingClientRect().width)<3)}:null};
 },checkChart);
 check(audit.overflow<=2&&audit.offscreen===0,'Clipped page or tab at '+width+'px.');
 if(profile){
   if(checkChart)audit.badgeLines=await projectBadge(page);
   check(audit.sampled>0&&audit.minimum>=4.5,'Review contrast on '+width+'px. Lowest sampled value '+audit.minimum+'.');
   if(checkChart)check(audit.chart?.aligned&&audit.chart.minFont>=10,'Native chart width or label size failed.');
 }
 return audit;
}
// Relative K2 resources share a path. The method, lowercase control tag and
// versioned fileName disambiguate them. Never match by handler path alone.
function profileRequest(page,profile,file){
 const source=new URL(page.url());
 if(!profile.packaged){
  const expected=profile.hosting.baseUrl+'/'+file.target;
  return u=>u.origin+u.pathname===expected;
 }
 const tag=profile.packaged.tag;
 const expected=new URL(file.url,source);
 const method=file.type==='css'?'GETCUSTOMCONTROLSTYLEFILE':'GETCUSTOMCONTROLSCRIPTFILE';
 const name=file.target;
 check(expected.origin===source.origin&&source.protocol==='https:'&&expected.pathname==='/Runtime/Runtime/AnonymousResources.ashx'&&
  expected.search==='?method='+method+'&controlName='+tag+'&fileName='+name&&name.startsWith(tag+'-')&&
  !expected.hash&&!expected.username&&!expected.password,'Unexpected profile resource URL.');
 return url=>url.origin===expected.origin&&url.pathname===expected.pathname&&
  [...expected.searchParams].every(([k,v])=>url.searchParams.getAll(k).length===1&&url.searchParams.get(k)===v)&&
  !url.searchParams.has('fileHash');
}
async function appearance(x,page,tabs){
 const {code,spec,dir}=x;
 if(!spec.application.styleProfile)return;
 const selector='[data-k2-workspace="'+code+'"]';
 await until(async()=>await page.locator(selector).count()===1,'The expected workspace is not applied.');
 const sheet=page.locator(selector);
 check(await sheet.locator('[data-k2-project-header]').count()===1,'Missing or duplicated header.');
 if(tabs){
  const header=await sheet.locator('[data-k2-project-header]').boundingBox();
  const bar=await sheet.locator('.tab-box.form-tabs > ul.tab-box-tabs').boundingBox();
  check(header&&bar&&header.y+header.height<=bar.y+1,'Tab strip is not below the shared header.');
 }
 const profile=json(path.join(dir,'style','profile.json'));
 if(profile.packaged){
  check(profile.packaged.tag===code.toLowerCase()+'-profile-assets'&&
   (await page.locator(profile.packaged.tag).count())===0,'The profile carrier must be unplaced.');
 }
 const observed=await page.evaluate(()=>({
   rows:performance.getEntriesByType('resource').map(r=>r.name).filter(h=>h.startsWith(location.origin+'/')),
   colour:getComputedStyle(document.querySelector('.runtime-form')).getPropertyValue('--k2sp-accent').trim()
 }));
 const rows=observed.rows.map(u=>new URL(u));
 check(observed.colour&&profile.styleProfile.files.length===3&&profile.styleProfile.files.every(f=>
   rows.filter(profileRequest(page,profile,f)).length===1),'Missing or duplicate profile resources.');
}
async function nativeFallback(x){
 const {owner,home,dir,code,mark,step}=x;
 const profile=json(path.join(dir,'style','profile.json'));
 const blocked=profile.styleProfile.files.find(f=>f.type==='js');
 check(blocked,'Missing progressive enhancement.');
 const p=await home(owner);
 const matches=profileRequest(p.t,profile,blocked);
 let count=0;
 step('native fallback without profile script');
 await p.t.route(matches,route=>{count++;return route.abort('blockedbyclient')});
 await p.reload();await owner.verify(p.t);
 check(count===1&&!await p.t.locator('[data-k2-workspace]').count(),'Did not isolate the optional script.');
 await p.click('New');await p.field('txtSubject').waitFor();
 check(await p.field('btnSave').isEnabled()&&await p.field('txtSubject').isEnabled(),'Fallback failed to expose the native editor.');
 await p.t.close();
 mark('native navigation and inputs when the profile script is blocked');
}
// Page width alone can hide a 960px register on a phone.
async function checkRegister(page,width){
 const grid=page.locator('.grid[data-register]:visible');
 await until(async()=>await grid.count()===1,'Expected one responsive register');
 const measure=()=>grid.evaluate(el=>{
   const body=el.querySelector('.grid-body'),first=body.querySelector('tr[aria-rowindex]');
   const fields=Array.from(body.querySelectorAll('td[role=columnheader]')).filter(c=>c.offsetWidth)
     .sort((a,b)=>a.getBoundingClientRect().left-b.getBoundingClientRect().left);
   if(fields.length&&getComputedStyle(fields[0].parentNode).direction==='rtl')fields.reverse();
   const aligned=!first||fields.every(h=>{
     const cell=first.querySelector('td[aria-colindex="'+h.getAttribute('aria-colindex')+'"]');
     return cell&&cell.offsetWidth&&Math.abs(cell.getBoundingClientRect().left-h.getBoundingClientRect().left)<2;
   });
   return {columns:fields.map(e=>e.dataset.recordColumn),aligned,overflow:body.scrollWidth-body.clientWidth};
 });
 const result=await measure();
 check(result.overflow<=2&&result.aligned,'Register overflow or column misalignment at '+width);
 const names=result.columns;
 check(names.slice(0,2).join('|')==='Reference|Subject'&&names.slice(-2).join('|')==='Due Date|Status','Essential record columns changed');
 if(width<=400){
   check(names.length===4,'Unexpected phone columns');
   const button=grid.locator('[data-table-toggle]');
   await button.click();await wait(240);
   try{check((await measure()).columns.length===8,'Full register unavailable')}
   finally{await button.click();await wait(240)}
   check((await measure()).columns.length===4,'Phone layout did not return');
 }else if(width>=1300)check(names.length===8,'Missing desktop columns');
 return names.length;
}
module.exports={fit,appearance,nativeFallback,projectBadge,profileRequest,checkRegister};
