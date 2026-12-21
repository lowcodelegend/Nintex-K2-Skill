'use strict';
const {check,until,wait}=require('./RuntimeChecks.cjs');
const path=require('node:path');
async function verifyHint(p,expected){
 const input=p.field('txtSubject');
 await input.waitFor();
 await until(()=>input.evaluate((e,text)=>{
   if(!e.matches('input')||!e.getBoundingClientRect().width)return false;
   // Some K2 TextBoxes render their watermark in value until focus.
   if(e.classList.contains('watermark'))return e.value===text;
   if(e.value)return false;
   if(e.placeholder===text)return true;
   const parent=e.closest('.input-control')||e.parentElement;
   return [...parent.querySelectorAll('[class*="watermark" i]')].some(n=>
    n.textContent.trim()===text&&n.getBoundingClientRect().width>0&&getComputedStyle(n).visibility!=='hidden');
 },expected),'Subject prompt not rendered.');
 await input.focus();
 await until(async()=>await input.inputValue()==='','Subject prompt became field content.');
 await input.blur();
}
async function intake(x){
 const {owner,peer,home,title,expense,mark,step,name,code,tabName,folder}=x;
 const demo=x.brief.exampleCase||{};
 const impact=demo.impact||'Inspection due this week';
 step('empty and role-specific dashboards');
 const a=await home(owner),b=await home(peer);
 check(!await b.field('btnNew').isVisible() && await a.field('btnNew').isVisible(),'New record affordance did not respect role.');
 check(!await a.t.locator('.runtime-list-item:visible').count() && !await b.t.locator('.runtime-list-item:visible').count(),'Expected fresh project lists.');
 check(!await a.t.locator('.tab-text:visible').filter({hasText:/^(Documents|History|Lines|Progress|People)$/}).count(),'Child tabs visible before parent');
 check(await a.t.locator('.row:has([name$=".Inbox"]) a.expand-vertical:visible').count()===1,'Notifications should start collapsed');
 mark('empty list, ordinary reviewer and submitter permissions');
 step('conditional draft');
 await a.click('New');
 await a.field('txtSubject').waitFor();
 if(x.brief.revisedSubjectHint){
  await verifyHint(a,x.brief.revisedSubjectHint);
  mark('revised native entry hint',{hint:x.brief.revisedSubjectHint});
 }
 check(!await a.field('lblStatus').isVisible() && !await a.field('btnReload').isVisible(),'New mode offered a reload.');
 step('accessible intake and keyboard validation');
 for(const label of ['Subject (required)','Department (required)','Description (required)'])
   check(await a.t.getByRole('textbox',{name:label,exact:true}).count()===1,'Missing or ambiguous input name.');
 check(await a.t.getByRole('combobox',{name:/^Priority.*Normal/i}).isVisible(),'Expected a labelled priority choice.');
 await a.field('txtSubject').focus();await a.t.keyboard.press('Tab');
 check(await a.field('txtDepartment').evaluate(e=>document.activeElement===e),'Unexpected keyboard order.');
 await a.field('btnSave').focus();await a.t.keyboard.press('Enter');
 await until(async()=>await a.has('OK')&&/Enter a subject, department and description/.test(await a.t.locator('body').innerText()),
   'Expected a field error on empty Save.');
 const focus=async()=>a.t.evaluate(()=>document.activeElement?.innerText?.trim());
 await until(async()=>await focus()==='OK','The rejection did not receive keyboard focus.');
 await a.t.keyboard.press('Enter');
 await until(async()=>!await a.has('OK')&&await focus()==='Save draft','Focus was not restored after rejection.');
 mark('native accessible names, keyboard order, validation, dialog focus and return');
 step('conditional draft');
 await a.input('txtSubject',title);
 await a.input('txtDepartment',demo.department||'Field services');
 await a.input('txtDetails',demo.description||'Document the site inspection.');
 const priority=a.t.getByRole('combobox').filter({visible:true}).first();
 const choose=async label=>{
   await priority.click();
   await a.txt(label).click();
   await until(async()=>(await priority.innerText()).trim()===label,'Priority choice was not applied.');
 };
 check(!await a.field('txtImpact').isVisible(),'Normal priority showed a conditional input.');
 await choose('Critical');await a.field('txtImpact').waitFor();
 await a.input('txtImpact','Retain on hide');
 await choose('Normal');
 await until(async()=>!await a.field('txtImpact').isVisible(),'Changing back did not hide Impact.');
 await choose('High');await a.field('txtImpact').waitFor();
 check(await a.field('txtImpact').inputValue()==='Retain on hide','Conditional edit discarded.');
 await a.input('txtImpact','');
 await a.error('Save',/Explain the impact/);
 check(await a.field('txtSubject').inputValue()===title,'Validation lost entered values.');
 await a.input('txtImpact',impact);
 await a.click('Save');await a.equals('lblStatus','Draft');
 await a.field('btnSubmit').waitFor();await wait(600);
 await a.t.screenshot({path:path.join(folder,'draft.png'),scale:'css'});
 mark('required and conditional rejection then saved draft');
 step('restricted dashboard');
 await b.refresh();
 check(!await b.has(title) && !await b.has('Draft'),'Unassigned peer saw draft details or totals.');
 await a.tab('Home');await a.seen(title);
 const filters=require('./ChartSelection.cjs');
 const route=filters.chartRoutes(x.spec,x.name).find(r=>r.field==='Status');
 const showStatus=route && await filters.plot(a.t,route).count();
 if(showStatus){
  const chart=filters.plot(a.t,route);
  await until(async()=>((await chart.textContent())||'').includes('Draft'),'Draft missing from status chart.');
  if(!await a.t.locator('select[data-chart-filter],select[data-status-filter]').isVisible())await a.expand(route.summary.slice(x.code.length+1));
  await filters.keyboardCategory(a.t,'Draft',route);
 }
 await a.seen(title);await a.open();
 check(await a.field('txtImpact').isVisible()&&await a.field('txtImpact').inputValue()===impact,'Stored priority did not hydrate the conditional field.');
 mark(showStatus?'personalized aggregate, status selection, parent selection and peer exclusion':'parent selection and peer exclusion');
 step('deferred related records');
 await firstUse(x,a);
 return {a,b};
}
async function firstUse(x,a){
 const {step,mark,tabName}=x;
 const ready=a.t.locator('[name=dlbLoadedFiles]').first();
 const flag=async()=> (await ready.textContent()).trim();
 check(await ready.count()===1&&await flag()==='','Secondary data loaded before use.');
 let calls=0;
 const origin=new URL(a.t.url()).origin;
 const requests=r=>{
  const u=new URL(r.url());
  if(r.method()==='POST'&&u.origin===origin&&/\/AjaxCall\.ashx$/i.test(u.pathname))calls++;
 };
 a.t.on('request',requests);
 try{
  step('initial Documents tab');
  await a.tab('Documents');
  await until(async()=>await flag()==='current','Expected a delayed Files read.');
  await wait(370);check(calls===1,'First focus needs exactly one call.');
  step('revisit Documents tab');
  await a.tab(tabName);await a.tab('Documents');await wait(440);
  check(calls===1,'Second focus repeated a read.');
  step('refresh parent before next child visit');
  await a.tab(tabName);await a.click('Reload');
  await until(async()=>await flag()==='','Refreshing the parent kept stale child state.');
  await wait(1200);const before=calls;
  await a.tab('Documents');
  await until(async()=>await flag()==='current','Could not reload children on focus.');
  await wait(340);check(calls-before===1,'Parent refresh did not schedule exactly one read.');
  check(await a.t.getByRole('application',{name:/TXT, PDF or PNG up to 1 MiB/i}).isVisible(),'Missing K2 attachment name.');
  check(await a.field('filUpload').evaluate(n=>!!n.closest('.row')?.querySelector('[name$=".Files"]')),'Upload missing from Files toolbar');
  step('return after Documents navigation');
  await a.tab(tabName);
  mark('secondary list first visit, return and explicit reload',{first:1,repeat:0,afterReload:1,programmatic:false,tabNavigation:true});
 }finally{a.t.off('request',requests)}
}
async function evidence(x,a){
 const {mark,step,filename,original,revised,tabName}=x;
 await a.tab('Documents');
 step('document versions');
 await a.attach(filename,original);
 await a.seen(filename);
 await a.equals('lblFileMessage','Saved '+filename+' (version 1).');
 await wait(550);await a.select(filename);
 await a.attach(filename,revised,'ReviseFile');
 await a.equals('lblFileMessage','Saved '+filename+' (version 2).');
 await wait(480);
 await a.select(filename);
 await a.input('txtFileVersion','9');
 await a.error('Fetch',/file version is unavailable/);
 await a.input('txtFileVersion','1');
 await a.click('Fetch');await a.equals('lblFileMessage',filename+' (version 1) is ready.');
 await a.download('filDownload',original,filename);
 await a.input('txtFileVersion','2');await a.click('Fetch');
 await a.equals('lblFileMessage',filename+' (version 2) is ready.');
 await a.download('filDownload',revised,filename);
 mark('upload, revision, invalid version, download both versions and compare content');
 step('withdraw supporting file');
 const other='Temp-'+x.run.id+'.txt';
 await a.click('ClearFile');await a.attach(other,'Temporary evidence\n');await a.seen(other);await wait(480);await a.select(other);
 await a.click('Withdraw');
 await until(async()=>!await a.has(other)&&await a.has(filename),'Withdraw did not retain only current evidence.');
 await a.tab(tabName);
 mark('withdraw with history retained');
}
module.exports={intake,evidence,verifyHint,firstUse};
