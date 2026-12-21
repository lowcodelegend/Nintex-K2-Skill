'use strict';
const {wait,check,until}=require('./RuntimeChecks.cjs');
const {intake,evidence}=require('./RecordIntake.cjs');
async function lines(x,a){
 const {step,mark,brief}=x;
 step('expense validation');
 await a.error('Submit',/valid expense line/);
 const amount=x.run.total,coin=brief.currency;
 const total=coin+' '+amount;
 await a.tab('Lines');
 const details=async(label,d)=>{
   await a.input('txtDate',d);
   await a.input('txtType','Travel');
   await a.input('txtDescription',label);
 };
 await details('Rail fare','2025-10-20');
 await a.input('txtAmount','-12');
 await a.error('AddLine',/positive amount/);
 await a.input('txtAmount','12.345');
 await a.error('AddLine',/positive amount/);
 await a.input('txtAmount','7.25');
 await a.input('txtDate','2050-01-01');
 await a.error('AddLine',/valid expense date/);
 await a.input('txtDate','2025-10-20');
 await a.click('AddLine');await a.seen('Rail fare');
 await wait(700);await a.select('Rail fare');await a.field('btnEditLine').waitFor();
 check(await a.field('txtType').inputValue()==='Travel','Missing line selection.');
 await a.input('txtAmount',x.run.parts[0]);await a.click('EditLine');
 await a.equals('lblLineMessage','Claim total '+coin+' '+x.run.parts[0]+'.');
 await details('Duplicate entry','2025-10-21');
 await a.input('txtAmount','0.27');await a.click('AddLine');await a.seen('Duplicate entry');
 await wait(710);await a.select('Duplicate entry');
 await a.field('btnRemoveLine').waitFor();
 check(await a.field('txtDescription').inputValue()==='Duplicate entry','Wrong selected line.');
 await a.click('RemoveLine');
 await until(async()=>!await a.has('Duplicate entry')&&await a.has('Rail fare'),'Wrong remaining line.');
 for(const [i,part] of x.run.parts.slice(1).entries()){
  const label='Connecting fare '+(i+1);
  await details(label,'2025-10-22');
  await a.input('txtAmount',part);await a.click('AddLine');
  await a.seen(label);
 }
 await a.equals('lblLineMessage','Claim total '+total+'.');
 await a.tab('Claim');await a.equals('lblAmount',total);
 if(brief.requireDocument)await a.error('Submit',/required supporting document/);
 mark('claim line validation, create, selection, update, delete, exact total and submission requirements',{total,lines:x.run.parts.length});
}
async function review(x){
 const {mark,step,owner,peer,managed,openTask,decide,reviewFile}=x;
 step('approval return');
 const first=await openTask(peer,x.stages.approval);
 await reviewFile(first);
 await first.error('Return',/Give a reason/);
 await decide(first,'Return','Add cost centre');
 const a=await managed();
 await a.current('Changes requested');
 await a.tab('History');await a.seen(x.stages.approval+'. Add cost centre');
 await a.tab('Claim');await a.input('txtDetails','Corrected site inspection. Cost centre 72.');
 await a.click('Save');await a.equals('lblMessage','Draft saved.');
 await wait(530);
 await a.click('Submit');await a.current('In progress');
 mark('return reason, reviewer download, correction and resubmission');
 step('approval and finance');
 const second=await openTask(peer,x.stages.approval);
 await decide(second,'Approve');
 const finance=await openTask(peer,x.stages.finance);
 check(await finance.value('outAmount')===x.brief.currency+' '+x.run.total,'Finance total mismatch.');
 await decide(finance,'Approve');
 await a.current('Approved');
 check(!await a.field('btnSubmit').isVisible()&&!await a.field('btnSave').isVisible(),'Final claim still editable.');
 await a.refresh();await a.expand('Inbox');for(const event of ['Approved','Changes requested']){
   const notice=a.t.locator('.grid[name="'+x.code+'.Inbox"] tr[aria-rowindex]').filter({has:a.t.getByText(x.title,{exact:true})}).filter({has:a.t.getByText(event,{exact:true})});
   await until(async()=>await notice.first().isVisible(),'Missing personalized notice for '+event);
 }
 const other=await x.home(peer);
 check(!await other.has(x.title)&&!await other.has('Approved'),'Finished claim visible to former reviewer.');
 mark('approval, threshold finance, immutable status, personalized notices and ended grant');
}
async function alternate(x){
 const {mark,step,brief,owner,peer,title,home,tasks,decide}=x;
 step('lower claim and rejection');
 const alt=title+' correction';
 const p=await home(owner);
 await p.click('New');
 await p.input('txtSubject',alt);await p.input('txtDepartment','Finance');
 await p.input('txtDetails','Expense claim subject to an eligibility check.');
 await p.click('Save');await p.equals('lblStatus','Draft');await wait(710);
 await p.tab('Lines');
 await p.input('txtDate','2025-08-01');await p.input('txtType','Travel');
 await p.input('txtDescription','Eligibility test');await p.input('txtAmount',x.run.lower);
 await p.click('AddLine');await p.seen('Eligibility test');
 if(brief.requireDocument){
   await p.tab('Documents');await p.attach('Small-'+x.run.id+'.txt','Small fare\n');await p.seen('Small-'+x.run.id+'.txt');
 }
 await p.tab('Claim');await p.click('Submit');await p.current('In progress');
 await p.tab('Progress');await p.stage(x.stages.approval,'Active');
 const higher=Number(brief.financeFrom)<=Number(x.run.lower);
 check(await p.has(x.stages.finance)===higher,'Unexpected finance stage at threshold.');
 const {list,rows}=await tasks(peer);
 const task=x.panel(await peer.task(list.t,()=>rows.locator('.WorklistItemFirstCell span').first().click()));
 await task.equals('outStage',x.stages.approval);await task.equals('outSubject',alt);
 await task.error('Reject',/Give a reason/);
 await decide(task,'Reject','Excluded by policy');
 await p.refresh();await p.open(alt);await p.equals('lblStatus','Rejected');
 mark('second record, exact threshold route, reason validation and terminal rejection',{financeIncluded:higher});
}
async function expense(x){
 const {a}=await intake(x);
 await lines(x,a);
 await evidence(x,a);
 x.step('start approval');
 await a.click('Submit');await a.current('In progress');
 x.mark('workflow started from saved parent');
 await review(x);await alternate(x);
}
module.exports={lines,review,expense,alternate};
