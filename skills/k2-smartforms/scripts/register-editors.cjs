'use strict';
const path=require('node:path');
const {journey,check,until,wait,json}=require('./RuntimeChecks.cjs');
const {list,has,navigate}=require('./RegisterList.cjs');

journey(async({dir,spec,code,contract,as,mark,step,folder})=>{
 const fixture=json(path.join(folder,'test.json'));
 const original=contract.samples.saved,edited=contract.samples.edited;
 const edit=process.argv[6]==='edit';
 const start=edit?original:edited,end=edit?edited:original;
 const key=fixture.passed.find(x=>x.event==='two records and live Query chart')?.one;
 const brief=json(path.join(dir,'brief.json'));
 check((edit||process.argv[6]==='restore')&&contract.kind==='register'&&brief.syntheticSharedEdits===true&&fixture.complete&&
   fixture.code===code&&Number.isInteger(key)&&key>0,'Require completed synthetic browser creation.');
 const inline=spec.application.views.some(v=>v.listSettings?.editOnDoubleClick);
 const dialog=spec.application.forms.find(f=>f.subformEditor);
 check(inline||dialog,'Missing editor.');
 const owner=await as('owner');
 const t=await owner.open(code+'.Home'),grid=list(t);
 const row=label=>grid.locator('.grid-content-cell-wrapper:visible').getByText(label,{exact:true}).first();
 const button=text=>t.getByText(text,{exact:true}).filter({visible:true}).first();
 const verify=async()=>{await until(()=>row(end).isVisible(),'Grid retained stale data');
  check(!await row(start).isVisible(),'Original value still displayed')};
 if(inline&&(edit||!dialog)){
  step('open update-only list');
  await navigate(t,owner,'Quick corrections',code+'.Corrections');
  await row(start).waitFor();
  check(!await button('Add').isVisible()&&!await button('Delete').isVisible()&&
    !await t.locator('.filterContainer:visible').count(),'Unexpected grid actions');
  const input=t.locator('input[name="Title Text Box"]:visible');
  const open=async dbl=>{
   if(dbl)await row(start).dblclick();
   else{await row(start).click();await wait(420);await button('Edit').click()}
   await input.waitFor();await wait(240);
   const id=t.locator('input[name="RecordId Text Box"]:visible');
   check(await id.inputValue()===String(key)&&!(await id.isEditable())&&await input.inputValue()===start,'Wrong edit binding');
  };
  const enter=async value=>{await input.fill(value);await input.press('Tab');await wait(500);await t.keyboard.press('Enter');await wait(440)};
  step('reject a blank title on an inline edit');
  if(brief.required?.includes('Title')){
   await open(true);await enter('');
   check(await input.isVisible()&&await t.locator('.invalid:visible').count()>0,'Inline validation did not block acceptance');
   await t.keyboard.press('Escape');await wait(320);
   await t.reload({waitUntil:'domcontentloaded'});await row(start).waitFor();
   mark('inline required field rejected');
  }
  step('cancel a correction');
  await open(!edit);await input.fill('Do not commit');await input.press('Escape');
  await until(()=>row(start).isVisible(),'Escape retained draft');
  check(!await has(grid,'Do not commit'),'Cancelled value still in grid');
  await t.reload({waitUntil:'domcontentloaded'});await row(start).waitFor();await wait(380);
  step('save a first edit from a fresh page');
  await open(edit);await enter(end);await verify();
  await button('Save').click();await wait(830);
  await t.reload({waitUntil:'domcontentloaded'});await verify();
  mark('single selection, Edit, double-click, Escape, Enter and Save',{key,edit});
 }else{
  step('check editor without a selected key');
  const target=dialog.subformEditor.target;
  const standalone=await owner.open(target);
  check(!await has(standalone.locator('body'),'Save')&&!await standalone.locator('.popup:visible').count(),
    'Unbound editor exposed Save or a technical error');
  await standalone.close();
  step('open native subform');
  await navigate(t,owner,'Full details',dialog.name);
  await row(start).waitFor();
  check(!await grid.locator('.grid-header:visible,.filterContainer:visible').count(),'Unwanted title bar or filter');
  const modal=t.locator('.sub-form iframe:visible');
  const child=modal.contentFrame();
  const field=k=>child.locator('input[name="'+k+' Text Box"]:visible');
  const save=child.getByText('Save',{exact:true}).filter({visible:true});
  const open=async()=>{
   await row(start).click();await save.waitFor();
   check(await field('RecordId').inputValue()===String(key)&&!await field('RecordId').isEditable()&&
    await field('Title').inputValue()===start,'Wrong subform record');
  };
  const fill=async v=>{await field('Title').fill(v);await field('Title').blur();await wait(240)};
  await open();
  if(brief.required?.includes('Title')){
   await fill('');await save.click();await wait(510);
   check(await modal.count()===1&&await child.locator('.invalid:visible').count()>0,'Invalid subform closed');
   mark('subform required field rejected');
  }
  await fill('Cancel this edit');await child.getByText('Cancel',{exact:true}).click();
  await modal.waitFor({state:'hidden'});await wait(370);await row(start).waitFor();
  step('reopen, save and refresh subform');
  await open();await fill(end);await save.click();await modal.waitFor({state:'hidden'});await verify();
  mark('guarded subform, Cancel, re-open, Save and parent refresh',{key,edit});
 }
 step('independent browser read');
 const p=await (await as('peer')).open(code+'.Home');
 await until(()=>has(list(p),end),'Second browser still sees the previous record');
 check(!await has(list(p),start),'Duplicate item after editing');
 await navigate(t,owner,'Home',code+'.Home');await verify();
 mark('shared header navigation and second browser read',{edit});
}).catch(()=>{console.error('Unable to start the register editor test.');process.exitCode=1});
