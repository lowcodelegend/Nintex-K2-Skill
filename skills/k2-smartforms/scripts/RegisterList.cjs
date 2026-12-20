'use strict';
const {check,until,wait}=require('./RuntimeChecks.cjs');
const list=t=>t.locator('.view').filter({has:t.locator('.grid-column-header-text[title="Title"]')}).last();
const has=(loc,label)=>loc.getByText(label,{exact:true}).filter({visible:true}).first().isVisible();
async function navigate(t,session,caption,target){
 const origin=new URL(t.url()).origin;
 await t.getByText(caption,{exact:true}).filter({visible:true}).first().click();
 await t.waitForURL(u=>u.origin===origin&&u.pathname.endsWith('/Form/'+encodeURIComponent(target)+'/'),{waitUntil:'domcontentloaded'});
 await t.locator('.runtime-form .view:visible').first().waitFor();
 await session.verify(t);await wait(350);
}
async function search(t,records,view,samples,first,second,mark){
 const q=records.locator('[id$="_quickSearchTxt"]:visible');
 const subset=()=>until(async()=>await has(records,first)&&!await has(records,second),'Search did not narrow to the requested row');
 const both=()=>until(async()=>await has(records,first)&&await has(records,second),'Reset did not recover both rows');
 if(view.listSearch){
  check(!await q.count()&&!await records.locator('.filterContainer:visible').count(),'Overlapping search tools');
  const spec=view.listSearch,target=spec.inputs[0].target;
  const value=k=>k==='Title'?first:samples.fields.find(f=>f.name===k).one;
  const input=records.locator('input[name="Search property '+target+'"]:visible');
  const press=async label=>{await records.locator('a.toolbar-button:visible').filter({hasText:label}).getByText(label,{exact:true}).first().click();await wait(330)};
  await input.fill('No such register entry');await input.blur();
  await press(spec.buttonText);await until(()=>has(records,'No items to display'),'Empty result missing');
  await input.fill(value(target));await input.blur();await press(spec.buttonText);await subset();
  const reset=spec.presets.find(p=>!Object.keys(p.values).length);
  await press(reset.text);await both();
  for(const p of spec.presets.filter(p=>p!==reset)){
   const term=p.values[target];
   await press(p.text);
   await until(async()=>await input.inputValue()===term,'Selected preset diverged from the search field');
   if(term===value(target))await subset();
   else if(term===(target==='Title'?second:samples.fields.find(f=>f.name===target).two))
    await until(async()=>await has(records,second)&&!await has(records,first),'Wrong preset');
   else await until(()=>has(records,'No items to display'),'Unexpected preset match');
   await press(reset.text);await both();
  }
  mark('dedicated search, empty result, exact match and reset',{presets:spec.presets.length-1});
 }else if(view.listSettings.filtering){
  await q.fill('Updated');await q.press('Enter');await subset();
  await q.fill('');await q.press('Enter');await both();
  mark('native quick search and reset');
 }else check(!await q.count(),'Unexpected search');
}
module.exports={list,has,navigate,search};
