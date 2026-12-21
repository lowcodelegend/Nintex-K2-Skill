'use strict';
const {check,until}=require('./RuntimeChecks.cjs');
module.exports=async function experience(x,a){
 const {code,owner,title,mark,spec,expense}=x;
 const p=a.t;
 const label=await a.value('lblSession');
 check(label.toLowerCase().includes(owner.principal.toLowerCase())&&label.includes('Submitter'),'Incorrect session roles');
 if(spec.application.styleProfile){
  const header=p.locator('[data-k2-project-header] [data-k2-identity]:visible');
  await until(async()=>await header.count()===1&&(await header.textContent()).trim()===label,'Header identity missing or stale');
 }
 await until(async()=>await p.locator('.GenericChartContainer:visible svg:visible').count()>=2,'Expected status and priority plots');
 const row=p.locator('tr:visible').filter({has:a.txt(title)}).last();
 const ref=(await row.innerText()).match(new RegExp(code+'-[0-9]{6,}'))?.[0];
 check(ref,'No record reference');
 await a.tab('About');
 await a.field('lblRoute').waitFor();
 check(await a.field('lblTerms').isVisible(),'Missing terminology');
 await a.tab('Home');await a.open();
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
 mark('role display, two charts, reference, About, record context and unselected file actions');
};
