'use strict';
const {check,until}=require('./RuntimeChecks.cjs');
module.exports=async function experience(x,a,charts=true){
 const {code,owner,title,mark,spec,expense}=x;
 const p=a.t;
 const label=await a.value('lblSession');
 check(label.toLowerCase().includes(owner.principal.toLowerCase())&&label.includes('Submitter'),'Incorrect session roles');
 if(spec.application.styleProfile){
  const header=p.locator('[data-k2-project-header] [data-k2-identity]:visible');
  await until(async()=>await header.count()===1&&(await header.textContent()).trim()===label.replace(/^(.+?)\s+\u00b7\s+(.+)$/,'$1 ($2)'),'Header identity missing or stale');
 }
 if(!charts)check(await p.locator('[data-landing]:visible').count()===1&&!await p.locator('.GenericChartContainer:visible').count(),'Compact workspace layout missing');
 else {
  const {chartRoutes,plot}=require('./ChartSelection.cjs');
  const routes=chartRoutes(spec,x.name);
  check(routes.length>0,'Expected an interactive dashboard');
  for(const route of routes){
   await until(async()=>await plot(p,route).locator('svg:visible').count()>0,'Missing plot for '+route.key);
  }
 }
 const row=p.locator('.grid[name$=".Register"] tr:visible').filter({has:a.txt(title)}).last();
 const ref=(await row.innerText()).match(new RegExp(code+'-[0-9]{6,}'))?.[0];
 check(ref,'No record reference');
 const dependent=['Documents','History','Progress',expense?'Lines':'People'];
 const tabFor=name=>p.locator('.form-tabs > .tab-box-tabs a.tab').filter({hasText:new RegExp('^'+name+'$')});
 if(spec.application.styleProfile){
  for(const name of dependent){
   const link=tabFor(name);
   await until(async()=>await link.isVisible()&&await link.getAttribute('aria-disabled')==='true'&&await link.getAttribute('tabindex')==='-1','Expected disabled '+name);
  }
  const docs=tabFor('Documents');
  await docs.evaluate(el=>el.click());
  await docs.focus();
  await p.keyboard.press('Enter');
  await p.keyboard.press('Space');
  check(await tabFor('Home').evaluate(el=>el.classList.contains('selected')),'Inactive tab opened');
 }
 await a.tab('About');
 await a.field('lblRoute').waitFor();
 check(await a.field('lblTerms').isVisible(),'Missing terminology');
 await a.tab('Home');await a.open();
 if(spec.application.styleProfile)for(const name of dependent){
  await until(async()=>await tabFor(name).isVisible()&&await tabFor(name).getAttribute('aria-disabled')!=='true','Tab stayed disabled after Open '+name);
 }
 check(await a.field('lblSubject').isVisible()&&!await a.field('txtSubject').isVisible(),'Expected a read-only summary for the terminal record');
 check(await a.value('lblSubject')===title&&!!await a.value('lblOwner'),'Missing subject or submitter');
 for(const [tab,field] of [['Documents','lblFileContext'],['Progress','lblPlanContext'],['History','lblHistoryContext'],expense?['Lines','lblClaimContext']:['People','lblPeopleContext']]){
  await a.tab(tab);await a.field(field).waitFor();
  const context=await a.value(field);
  check(context.includes(ref)&&context.includes(title),'Lost record on '+tab);
  const hidden={Documents:['filUpload','txtFileType'],Progress:['txtStage','txtDays','txtPlanNote'],People:['btnInvite','btnRevoke'],History:['txtNote'],Lines:['txtAmount','btnRemoveLine']};
  for(const id of hidden[tab])check(!await a.field(id).isVisible(),'Inapplicable control on terminal record '+id);
  if(tab==='Documents')check(!await a.field('btnFetch').isVisible()&&!await a.field('btnWithdraw').isVisible(),'Actions without a file');
 }
 await a.tab('Home');
 mark(charts?'role display, all linked charts, reference, About, record context and unselected file actions':'compact landing, role display, reference, About, record context and unselected file actions');
};
