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
 const audit=await page.evaluate(inspectChart=>{
  const visible=e=>e&&e.getClientRects().length&&e.offsetWidth&&e.offsetHeight;
  const form=document.querySelector('.runtime-form'),html=document.documentElement;
  const clip=e=>Math.round(e.scrollWidth-e.clientWidth);
  const tiles=[...document.querySelectorAll('.tab-box-tabs > li a')].filter(visible);
  const chart=document.querySelector('.GenericChartContainer');
  const plot=chart?.querySelector('svg');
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
   chart:inspectChart&&plot?{minFont:Math.min(...[...plot.querySelectorAll('text')].map(e=>parseFloat(getComputedStyle(e).fontSize))),
     aligned:Math.abs(plot.getBoundingClientRect().width-chart.getBoundingClientRect().width)<3}:null};
 },checkChart);
 check(audit.overflow<=2&&audit.offscreen===0,'Clipped page or tab at '+width+'px.');
 if(profile){
   if(checkChart)audit.badgeLines=await projectBadge(page);
   check(audit.sampled>0&&audit.minimum>=4.5,'Review contrast on '+width+'px. Lowest sampled value '+audit.minimum+'.');
   if(checkChart)check(audit.chart?.aligned&&audit.chart.minFont>=10,'Native chart width or label size failed.');
 }
 return audit;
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
 const urls=profile.styleProfile.files.map(p=>new URL(profile.hosting.baseUrl+'/'+p.target).href);
 const passed=await page.evaluate(expected=>{
  const rows=performance.getEntriesByType('resource').map(row=>new URL(row.name).origin+new URL(row.name).pathname);
  return expected.every(url=>rows.filter(h=>h===url).length===1)&&
   getComputedStyle(document.querySelector('.runtime-form')).getPropertyValue('--k2sp-accent').trim().length>0;
 },urls);
 check(passed,'Missing or duplicate profile resources.');
}
async function nativeFallback(x){
 const {owner,home,dir,code,mark,step}=x;
 const profile=json(path.join(dir,'style','profile.json'));
 const blocked=profile.styleProfile.files.find(f=>f.type==='js');
 check(blocked,'Missing progressive enhancement.');
 const p=await home(owner);
 const url=profile.hosting.baseUrl+'/'+blocked.target;
 let count=0;
 step('native fallback without profile script');
 await p.t.route(request=>request.origin+request.pathname===url,route=>{count++;return route.abort('blockedbyclient')});
 await p.reload();await owner.verify(p.t);
 check(count===1&&!await p.t.locator('[data-k2-workspace]').count(),'Did not isolate the optional script.');
 await p.click('New');await p.field('txtSubject').waitFor();
 check(await p.field('btnSave').isEnabled()&&await p.field('txtSubject').isEnabled(),'Fallback failed to expose the native editor.');
 await p.t.close();
 mark('native navigation and inputs when the profile script is blocked');
}
module.exports={fit,appearance,nativeFallback,projectBadge};
