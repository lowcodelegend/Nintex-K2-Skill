'use strict';
const {wait,until,check}=require('./RuntimeChecks.cjs');
const {intake,evidence}=require('./RecordIntake.cjs');
async function setup(x){
 const {owner,peer,home,step,mark,code,panel}=x;
 step('manager form and role boundary');
 const b=await home(peer);
 check(!await b.field('btnSetup').isVisible(),'Setup offered to reviewer.');
 const denied=await peer.open(code+'.Setup',{},true);
 await until(async()=> (await denied.locator('body').innerText()).includes(code+'.Setup')&&
   /not authorized|authorized to run|permission|access denied/i.test(await denied.locator('body').innerText()),'Expected a K2 permission response.');
 check(!await denied.locator('[name=btnCalendar]').count(),'Restricted View rendered.');
 await denied.close();await b.t.close();
 const a=await home(owner);
 await a.click('Setup');
 await a.t.waitForURL(u=>u.pathname.endsWith('/Form/'+code+'.Setup/'),{timeout:13000});
 const admin=panel(a.t);
 await admin.field('btnDefineOptional').waitFor();
 if(await admin.field('lblStageScope').count()){
  for(const name of ['lblStageScope','lblHolidayScope','lblDemo'])check(await admin.field(name).isVisible(),'Settings must explain '+name);
  const columns=await a.t.locator('.grid[name="'+code+'.Definition"] td[role=columnheader]:visible .grid-column-header-text').allTextContents();
  check(columns.map(t=>t.trim()).join('|')==='Stage|Days|Role|Type','Template label drift');
 }
 await owner.verify(a.t);
 mark('manager navigation, ordinary reviewer direct URL denial and absent setup controls');
 step('new review template and business calendar');
 await admin.input('txtStepName',x.sample.template);await admin.input('txtStepDays','31');
 await admin.error('DefineOptional',/1 to 30 business days/);
 await admin.input('txtStepDays','4');await admin.input('txtStepName',x.stages.review);
 await admin.error('DefineOptional',/unique stage name/);
 await admin.input('txtStepName',x.sample.template);await admin.click('DefineOptional');
 await admin.seen(x.sample.template);
 const day=new Date(await admin.value('lblCurrentDay')+'T00:00:00Z');
 do{day.setUTCDate(day.getUTCDate()+1)}while(day.getUTCDay()===0||day.getUTCDay()===6);
 await admin.input('txtHoliday',day.toISOString().slice(0,10));await admin.input('txtHolidayName','Office closure');
 await admin.click('Calendar');await admin.equals('lblPolicyMessage','Holiday saved for future due dates.');
 await admin.input('txtHoliday',day.toISOString().slice(0,10));await admin.input('txtHolidayName','Repeat closure');
 await admin.error('Calendar',/closure already exists/);
 mark('duplicate template and holiday rejected');
 await admin.click('Back');
 await a.t.waitForURL(u=>u.pathname.endsWith('/Form/'+code+'.Home/'),{timeout:12000});
 await a.ready();await a.t.close();
 mark('duration rejection, future template, holiday and return navigation');
}
async function participation(x,a,b){
 const {peer,step,mark,title}=x;
 step('invite, participate and revoke');
 await a.tab('People');
 check(!await a.field('btnInvite').isVisible()&&!await a.field('btnRevoke').isVisible(),'Participant mutation without a selection');
 await a.select(peer.principal);await a.equals('txtParticipant',peer.principal);
 check(!await a.field('btnRevoke').isVisible(),'Candidate offered removal');
 await a.click('Invite');
 await a.equals('lblAccessMessage','Participant added.');await a.seen(peer.principal);
 await b.refresh();await b.expand('Inbox');await b.seen('Access');await b.open();
 check(!await b.field('btnSave').isVisible(),'Participant saw an owner action.');
 await require('./RecordMembership.cjs').challenge(x,b,process.argv[7],process.argv[8]);
 await b.reload();await b.open();
 await b.tab('History');await b.input('txtNote','Participant response');await b.click('Comment');
 await b.seen('Participant response');
 await a.select(peer.principal);await a.error('Revoke',/Another user changed/);
 await a.tab('Case');await a.click('Reload');await wait(1270);await a.tab('People');
 await a.select(peer.principal);check(!await a.field('btnInvite').isVisible(),'Existing member offered invitation');await a.click('Revoke');
 await a.equals('lblAccessMessage','Participant removed. Separate task grants still apply.');
 await b.input('txtNote','Should be refused');await b.error('Comment',/record is unavailable/);
 await b.refresh();
 check(!await b.has(title)&&!await b.has('Draft')&&!await b.has('Access'),'Revoked peer retained read access.');
 await b.t.close();
 mark('invitation, comment, conflict, reopen, revocation, open-page denial and empty restricted dashboard');
}
async function transfer(x,share){
 const {peer,owner,tasks,code}=x;
 const {list,rows}=await tasks(peer);
 const t=list.t;
 await rows.locator('.WorklistTableSelectGridArrow').click();
 await t.locator('.worklist-action-icon-'+(share?'share':'redirect')+':visible').click();
 if(share)await list.txt('Add').click();
 const popup=t.locator('.popup-body-content:visible').last();
 await popup.locator('.worklistUserLookupTextbox:visible').waitFor();
 const [provider,username]=owner.principal.split(':');
 const security=popup.locator('tr.picker-collection-advanced-search-area').filter({hasText:'Security Label'});
 if(!await security.isVisible())await popup.locator('.search-expander').click();
 const label=security.locator('span.styling-font').last();
 if((await label.innerText()).trim().toLowerCase()!==provider.toLowerCase()){
   await label.click();await list.txt(provider).click();
 }
 check((await label.innerText()).trim().toLowerCase()===provider.toLowerCase(),'Wrong K2 label.');
 await popup.locator('.worklistUserLookupTextbox').fill(username);
 await popup.locator('.worklistUserLookupIconWrapper').click();
 const target=popup.locator('.picker-collection-grid-row:visible').filter({has:t.locator('.picker-collection-grid-row-user-FQN').filter({hasText:owner.principal})});
 const exact=async locator=>{
   const identities=locator.locator('.picker-collection-grid-row-user-FQN');
   return await identities.count()===1&&(await identities.textContent()).toLowerCase()===owner.principal.toLowerCase();
 };
 await until(()=>exact(target),'No exact recipient under the expected provider.',22000);
 // K2 can display a matched identity while its lookup overlay is still busy.
 // Trial waits only for clickability. Re-read the exact identity before selection.
 const hit=target.locator('.picker-collection-grid-row-user-display-name');
 await hit.click({trial:true,timeout:24000});
 check(await exact(target),'Lookup result changed.');
 await hit.click({timeout:10000});
 const ok=t.getByText('OK',{exact:true}).filter({visible:true}).last();
 check(await exact(target)&&await target.evaluate(row=>row.classList.contains('selected')),'Recipient changed.');
 await ok.click();
 if(share){
   await until(async()=>await t.locator('.popup-body-content:visible').count()===1 &&
     (await popup.innerText()).includes('Shared With')&&await exact(popup),'Unexpected Share destination.');
   await ok.click();
 }
 await until(async()=>!await t.locator('.popup-body-content:visible').count(),'Uncertain K2 transfer.');
 await wait(850);
 check(await rows.count()===(share?1:0),'Unexpected original worklist entry after transfer.');
 await t.close();
}
async function changePlan(x,a){
 const {step,mark,panel,owner,code}=x;
 step('template changes do not affect active instances');
 const cfg=panel(await owner.open(code+'.Setup'));
 await cfg.seen(x.sample.template);await cfg.select(x.sample.template);await cfg.click('RetireStep');
 await cfg.equals('lblPolicyMessage','Optional template stage retired.');
 await a.click('Reload');await wait(1150);await a.tab('Progress');
 await a.stage(x.sample.template,'Pending');await a.stage(x.stages.review,'Active');
 await a.input('txtStage',x.sample.visit);await a.input('txtDays',2);
 await a.error('Insert',/reason for changing/);
 await a.input('txtPlanNote','Verify the site conditions');await a.click('Insert');
 await a.stage(x.sample.visit,'Pending');
 await a.select(x.sample.template);await a.error('MoveUp',/reason for changing/);
 await a.input('txtPlanNote','Read prior records before optional follow-up');await a.click('MoveUp');
 await a.equals('lblPlanMessage','Pending stages reordered.');
 await wait(400);
 await a.select(x.stages.optional);await a.error('Skip',/Record why/);
 await a.input('txtPlanNote','Covered by the inspection');await a.click('Skip');
 await a.stage(x.stages.optional,'Skipped');
 mark('retained snapshot, runtime insertion, ordering and optional skip with reason');
 return cfg;
}
async function grants(x,a,cfg){
 const {step,mark,peer,owner,openTask,decide,reviewFile,home}=x;
 step('delegate to manager');
 await a.select(x.stages.review);await a.input('txtPlanNote','Share with lead investigator');
 await a.click('GrantDelegate');await until(async()=>/Alternate decision/.test(await a.value('lblPlanMessage')),'Manager delegation not recorded.');
 await transfer(x,true);
 const delegated=await openTask(owner,x.stages.review);
 await reviewFile(delegated);await decide(delegated,'Complete');
 mark('authorized K2 Share to exact recipient, retained owner, delegated attachment and action');
 step('redirect after removing decision rights');
 const old=await openTask(peer,x.sample.visit);
 await a.tab('Case');await a.click('Reload');await wait(1100);await a.tab('Progress');
 await a.stage(x.sample.visit,'Active');await a.select(x.sample.visit);
 await a.input('txtPlanNote','Transfer to the manager');await a.click('GrantRedirect');
 await until(async()=>!await a.field('btnGrantRedirect').isVisible(),'Stale transfer action.');await wait(420);
 await old.error('Complete',/unavailable|not authorized/i);await old.t.close();
 await finishRedirect(x,a,cfg);
}
async function finishRedirect(x,a,cfg){
 const {step,mark,peer,owner,openTask,decide,home}=x;
 step('native redirect after application grant');
 await transfer(x,false);
 const redirected=await openTask(owner,x.sample.visit);await decide(redirected,'Complete');
 mark('redirect, original page denial and target completion');
 step('deadline, reminder and escalation');
 await a.tab('Case');await a.click('Reload');await wait(1050);await a.tab('Progress');
 await a.stage(x.sample.template,'Active');await a.select(x.sample.template);
 await a.error('Reminder',/due or overdue/);
 await cfg.input('txtShift','8');await cfg.click('AdvanceDay');
 await cfg.equals('lblPolicyMessage','Test calendar advanced within this workspace.');
 await a.click('Reminder');
 await a.equals('lblPlanMessage','Reminder recorded in the assigned user inbox.');
 const notified=await home(peer);await notified.expand('Inbox');await notified.seen('Reminder');await notified.t.close();
 await a.select(x.sample.template);await a.error('Reminder',/already been sent/);await a.click('Escalate');
 await a.equals('lblPlanMessage','Overdue work escalated to the manager.');
 await cfg.t.close();
 mark('early and duplicate reminder denied, inbox delivered, overdue escalation approved');
}
async function investigation(x){
 await setup(x);
 await require('./RecordSchedule.cjs').schedule(x,false);
 const {a,b}=await intake(x);
 await reviewDraft(x,a,b);
}
async function reviewDraft(x,a,b){
 await a.equals('lblStatus','Draft');
 check(await a.field('txtSubject').inputValue()===x.title,'Wrong draft record.');
 await participation(x,a,b);
 if(x.brief.requireDocument){
  await a.current('Draft');await a.error('Submit',/required supporting document/);
  x.mark('missing case evidence blocked submission');
 }
 await evidence(x,a);
 x.step('case start');await a.click('Submit');await a.current('In progress');
 const cfg=await changePlan(x,a);
 await grants(x,a,cfg);
}
async function completion(x){
 const {owner,peer,managed,openTask,decide,confirmOnly,mark,step}=x;
 step('overdue assignment and independent work');
 const a=await managed();await a.tab('Progress');
 await a.stage(x.sample.template,'Active');
 await a.input('txtStage',x.sample.independent);await a.input('txtDays','2');
 await a.error('AddWork',/reason for changing/);
 await a.input('txtPlanNote','Seek independent advice');await a.click('AddWork');
 await until(async()=>/Independent work saved|Refresh to verify/.test(await a.value('lblPlanMessage')) ||
   await a.has(x.sample.independent),'No acknowledgement of independent work. Reconcile before continuing.');
 await wait(1100);await a.click('RefreshPlan');
 await a.stage(x.sample.independent,'Active');
 const task=await openTask(owner,x.sample.template);
 await decide(task,'Complete');
 mark('manager received escalated task, separate K2 process started and original process advanced');
 step('reissued ad hoc task and guarded closure');
 await confirmOnly(peer);
 const closing=await openTask(owner,x.stages.closure);
 await closing.error('Complete',/Complete independent work/);
 const additional=await openTask(peer,x.sample.independent);
 await decide(additional,'Complete');
 await closing.error('Complete',/Another user changed/);
 await closing.t.reload({waitUntil:'domcontentloaded'});await owner.verify(closing.t);
 await closing.equals('outStage',x.stages.closure);await decide(closing,'Complete');
 mark('direct Confirm reissued work, independent work blocked closure, stale decision refused then recovered');
 step('closed case, reopen and cancel');
 await a.tab('Case');await a.current('Closed');
 await a.tab('History');await until(async()=>await a.t.locator('span.runtime-list-item:visible').count()>0,'Closed history empty.');
 check(!await a.field('txtNote').isVisible()&&!await a.field('btnComment').isVisible(),'Closed history offered editing.');
 await a.tab('Case');check(!await a.field('txtExplanation').isVisible(),'Unexpected reason before choosing a command.');
 await a.click('ExplainReopen');await a.error('Reopen',/reason to reopen/);
 await a.input('txtExplanation','Additional correspondence');await a.click('Reopen');await a.equals('lblStatus','Draft');await wait(500);
 await a.click('Submit');await a.current('In progress');
 await a.tab('Progress');await a.stage(x.stages.review,'Active');
 check(!await a.has(x.sample.template)&&!await a.has(x.sample.visit)&&!await a.has(x.sample.independent),'Snapshot leaked into next cycle.');
 await a.tab('Case');await a.click('Explain');await a.input('txtExplanation','Reopened review withdrawn');await a.click('Cancel');await a.equals('lblStatus','Cancelled');
 await confirmOnly(peer);
 mark('closure, reasoned reopening, fresh template, cancellation and outstanding work acknowledged');
 // Keep the deadline valid for both K2 grant verification and handoff.
 step('restore the test calendar');
 const cfg=x.panel(await owner.open(x.code+'.Setup'));
 await cfg.field('btnResetDay').waitFor();
 await cfg.click('ResetDay');await cfg.equals('lblPolicyMessage','Test calendar restored to today.');
 const actual=await cfg.value('lblCurrentDay');
 check(actual===new Date().toISOString().slice(0,10),'The simulation is still in effect.');
 await cfg.t.close();
 mark('simulation date restored');
 await require('./RecordExamples.cjs').authorDrafts(x);
 await require('./RecordSchedule.cjs').schedule(x,true);
}
module.exports={investigation,completion,finishRedirect,reviewDraft};
