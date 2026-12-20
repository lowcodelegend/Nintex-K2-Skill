'use strict';
// Generated applications only. Review each actual Form in its own disposable page.
// The landing page, a Runtime load and a clean SDK read cannot attest the Rules Designer.
const fs=require('node:fs');
const read=p=>JSON.parse(fs.readFileSync(p,'utf8').replace(/^\uFEFF/,''));
const guid=/^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/;
function check(ok){if(!ok)throw Error('Designer contract')}
function same(a,b){return [...a].sort().join('|')===[...b].sort().join('|')}
function plan(app,inventory){
 const code=app.solutionCode;
 check(/^[A-Z]{3,4}$/.test(code)&&inventory.code===code&&app.rootCategoryPath===inventory.root&&
       inventory.root.startsWith('K2 Skills\\'+code+'.')&&app.forms.length&&app.views.length);
 const find=(item,kind)=>{
  check(item.name.startsWith(code+'.')&&!item.reuseExisting&&!/[\r\n\t]/.test(item.name));
  const set=inventory.artifacts.filter(i=>i.kind===kind&&i.name===item.name);
  check(set.length===1&&guid.test(set[0].id)&&set[0].version>0);
  return set[0];
 };
 const views=new Map(app.views.map(v=>[v.name,find(v,'View').id]));
 const forms=app.forms.map(f=>{
  const {id,name,version}=find(f,'Form');
  const ids=f.views.map(v=>views.get(v));
  check(ids.length&&ids.every(Boolean));
  return {name,id,version,ids};
 });
 const all=[...views.values(),...forms.map(f=>f.id)];
 check(new Set(all).size===app.views.length+app.forms.length&&
       same(all,inventory.artifacts.filter(i=>['Form','View'].includes(i.kind)).map(i=>i.id))&&
       same(views.values(),new Set(forms.flatMap(f=>f.ids))));
 return forms;
}
function verify(target,result){
 check(target.name===result.name&&target.id===result.id&&same(target.ids,result.canvases)&&
       same(new Set(target.ids),new Set(result.items))&&result.events>0);
 check(result.validations===0&&result.badges===0&&result.pageErrors===0&&result.popups===0);
 return {id:result.id,version:target.version,viewIds:result.canvases.sort(),events:result.events,
   validations:result.validations,badges:result.badges,pageErrors:result.pageErrors,popups:result.popups};
}
function snapshot(){
 const doc=SourceCode.Forms.Designers.Common.getDefinitionXML();
 const frm=doc.querySelector('Form[ID]');
 const host=document.querySelector('#FormDesigner');
 const ids=(nodes,key)=>[...nodes].map(e=>e.getAttribute(key).toLowerCase());
 const validations=[...doc.querySelectorAll('[ValidationStatus]')].filter(e=>
  /Missing|Error|Warning/i.test(e.getAttribute('ValidationStatus')));
 const badges=host.querySelectorAll('.view-canvas.error,.wizard-step-content.error,li.error,.tab-icon.error,.view-event.error,'+
     '.view-canvas.warning,.wizard-step-content.warning,li.warning,.tab-icon.warning,.view-event.warning');
 const problems=ids(host.querySelectorAll('.view-canvas[viewid].error,.view-canvas[viewid].warning'),'viewid');
 return {id:frm.getAttribute('ID').toLowerCase(),name:frm.querySelector('Name').textContent,
   canvases:ids(host.querySelectorAll('div.view-canvas[viewid]'),'viewid'),
   items:ids(frm.querySelectorAll('Panels Item[ViewID]'),'ViewID'),
   events:frm.querySelectorAll('Event').length,validations:validations.length,badges:badges.length,problems};
}
async function inspect(ctx,root,target,step){
 const t=await ctx.newPage();
 let pageErrors=0,popups=0;
 t.on('pageerror',()=>pageErrors++);
 t.on('dialog',async d=>{popups++;await d.dismiss().catch(()=>{})});
 t.on('popup',async child=>{popups++;await child.close().catch(()=>{})});
 t.setDefaultTimeout(20000);
 try{
  await t.setViewportSize({width:1500,height:920});
  const res=await t.goto(root.href,{waitUntil:'domcontentloaded',timeout:35000});
  check(res?.ok()&&new URL(t.url()).origin===root.origin);
  await t.locator('#AppStudioIntroOSB').waitFor({state:'visible'});
  step('searching');
  await t.locator('a.browse-button:visible').first().click();
  const search=t.locator('#SearchText');
  await search.fill(target.name);
  await search.press('Enter');
  const exact=new RegExp('^'+target.name.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')+'$');
  const row=t.locator('#AppStudioSearchGrid tr.form .grid-content-cell-wrapper').filter({hasText:exact});
  await row.waitFor();
  check(await row.count()===1);
  await row.click();
  step('opening the exact selected Form without checkout');
  const edit=t.locator('#ExplorerContent span.title:visible').filter({hasText:/^Edit$/i});
  await edit.waitFor();
  check(await row.evaluate(e=>e.closest('tr').classList.contains('selected')));
  await edit.click();
  step('waiting for layout and analyzed events');
  await t.locator('#FormDesigner').waitFor({state:'visible'});
  await t.waitForFunction(size=>{
   const host=document.querySelector('#FormDesigner:not(.intro)');
   if(!host||host.querySelectorAll('div.view-canvas[viewid]').length!==size)return false;
   const d=window.SourceCode?.Forms?.Designers?.Common;
   return !!d?.getDefinitionXML()?.querySelector('Form[ID] Event');
  },target.ids.length,{timeout:40000});
  await t.waitForTimeout(550);
  const initial=await t.evaluate(snapshot);
  check(initial.name===target.name&&initial.id===target.id);
  step('reviewing layout and Rules');
  const rules=t.locator('li a span.text:visible').filter({hasText:/^Rules$/});
  check(await rules.count()===1);
  await rules.click();
  await t.waitForTimeout(800);
  check(new URL(t.url()).origin===root.origin);
  const current=await t.evaluate(snapshot);
  const details={pageErrors,popups:popups+await t.locator('.popup:visible').count()};
  if(initial.badges||initial.validations||current.badges||current.validations){
   const views=[...new Set([...initial.problems,...current.problems])].filter(id=>target.ids.includes(id));
   console.error('Designer validation flags '+JSON.stringify({form:target.id,views,flags:current.validations,badges:initial.badges}));
  }
  verify(target,{...initial,...details});
  return verify(target,{...current,...details});
 }finally{await t.close().catch(()=>{})}
}
async function run(){
 const [origin,port,manifest,inventory]=process.argv.slice(2);
 const source=read(manifest),root=new URL('/Designer/',origin);
 check(root.origin===origin&&root.protocol==='https:'&&new URL(source.verification.runtimeBaseUrl).origin===origin);
 const forms=plan(source.application,read(inventory)),reports=[];
 const {chromium}=require('playwright-core');
 let browser,context;
 try{
  if(port==='integrated'){
   browser=await chromium.launch({channel:'msedge',headless:true});
   context=await browser.newContext();
  }else{
   check(port==='9346');
   browser=await chromium.connectOverCDP('http://127.0.0.1:'+port,{timeout:6000});
   context=browser.contexts()[0];
  }
  for(const form of forms){
   let operation='opening Designer';
   try{reports.push(await inspect(context,root,form,s=>operation=s))}
   catch{console.error('Designer stopped while '+operation+' on '+form.id+'.');throw Error('authoring')}
  }
  console.log(JSON.stringify({forms:reports}));
 }finally{if(browser)await browser.close()}
}
if(require.main===module)run().catch(()=>{console.error('No Designer authoring success inferred.');process.exitCode=1});
module.exports={plan,verify};
