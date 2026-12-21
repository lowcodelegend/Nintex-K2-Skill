'use strict';
const path=require('node:path'),crypto=require('node:crypto');
const {journey,json,until,check,wait}=require('./RuntimeChecks.cjs');
const {fixture}=require('./ExpensePanel.cjs');

function claims(x){
 const {folder,code,matrix}=x;
 const run=json(path.join(folder,'scenario.json'));
 check(run.code===code&&/^[0-9a-f]{8}$/.test(run.id)&&/^\d{4}-\d\d-\d\d$/.test(run.date),'Unexpected trial seed.');
 const ceiling=Math.round(Number(x.brief.financeFrom)*100);
 const cash=minor=>(minor/100).toFixed(2);
 const receipt=(key,description,category,amount)=>({
   name:key+'.txt',body:'Synthetic expense '+run.id+' '+key+'\n',description,category,amount,date:run.date
 });
 const travel=(key,title,minor)=>receipt(key,title,matrix.standard,cash(minor));
 const always=matrix.rows.find(r=>Number(r.amount)===0);
 const lodging=matrix.rows.find(r=>r.category==='Hotels'&&Number(r.amount)>0)||matrix.rows.find(r=>r.category===matrix.standard);
 const make=(id,title,lines)=>({id,title:title+' '+run.id,lines,
    total:cash(lines.reduce((s,l)=>s+Math.round(Number(l.amount)*100),0)),cost:'C10'+id});
 return [
  make(1,'Client visit',[travel('rail','Rail fare',ceiling-27),travel('bag','Baggage',27)]),
  make(2,'Site inspection',[travel('site','Return ticket',ceiling-1)]),
  make(3,'Team visit',matrix.parts.map((amount,i)=>receipt('part'+(i+1),i?'Afternoon session':'Morning session',matrix.category,amount))),
  make(4,'Field equipment',[receipt('equipment','Field kit',always?.category||matrix.standard,always?'1.00':cash(ceiling))]),
  make(5,'Overnight training',[receipt('stay','Overnight stay',lodging.category,lodging.amount)])
 ];
}
async function openTrip(x,c){
 const p=await x.home();await p.select(c.title);
 await until(async()=>await p.field('txtPurpose').inputValue()===c.title&&await p.field('txtCostCentre').inputValue()===c.cost&&
   await p.field('btnAddLine').isVisible(),'Reopen returned incorrect trip.');
 return p;
}
async function selectLine(p,item){
 await p.select(item.description);
 await until(async()=>await p.field('btnEditLine').isVisible()&&
  await p.field('txtDescription').inputValue()===item.description&&
  (await p.field('filReceipt').innerText()).includes(item.name),'Line did not reload with its file.');
 await wait(180);
}
async function add(p,line,guard=false){
 await p.input('txtExpenseDate',line.date);
 await p.setCategory(line.category);
 await p.input('txtDescription',line.description);
 await p.input('txtAmount',line.amount);
 if(guard)await p.denied('AddLine','Enter a date, category, description and amount. Attach a receipt.');
 await p.attach(line);
 await p.click('AddLine');
 await p.seen(line.description);
 await until(async()=>/^[1-9]\d*$/.test(await p.value('lblLine')),'No saved receipt number.');
}
async function submit(x,c){
 const {step,mark}=x;
 step('trip '+c.id);
 let p=await x.home();
 await p.click('New');
 if(c.id===1)await p.denied('CreateTrip','Enter a purpose and cost centre.');
 await p.input('txtPurpose',c.title);await p.input('txtCostCentre',c.cost);
 await p.click('CreateTrip');await p.field('btnAddLine').waitFor();
 const reference=Number(await p.value('lblTrip'));
 check(Number.isSafeInteger(reference)&&reference>0,'Expected a claim reference.');
 if(c.id===1){
   await p.denied('Submit','Add or select an expense with a receipt before submitting.');
   await p.t.close();p=await openTrip(x,c);
   check(Number(await p.value('lblTrip'))===reference,'Trip changed on reopen.');
   mark('draft reopened',{reference});
   const spare={...c.lines[0],amount:'1.00',name:'remove.txt',description:'Remove this item',body:'Synthetic removal\n'};
   step('remove an item');
   await add(p,spare,true);mark('missing receipt blocked');
   await selectLine(p,spare);await p.click('RemoveLine');
   await until(async()=>!await p.txt(spare.description).isVisible()&&await p.txt('Check items').isVisible(),'Item remained after removal.');
   mark('empty submission blocked');mark('draft item removed');
 }
 for(const line of c.lines){
  step('add '+line.name);await add(p,line);
  mark('receipt staged',{claim:c.id,name:line.name,number:Number(await p.value('lblLine')),
    sha256:crypto.createHash('sha256').update(line.body).digest('hex')});
 }
 await p.seen('Ready');await p.seen(c.total);
 mark('total shown',{claim:c.id,amount:c.total});
 if(c.id===1)await capture(x,p,'claim');
 step('submit '+c.id);
 await p.click('Submit');
 await p.seen('Sent for review. Check History or Tasks for updates.');
 check(!await p.field('btnSubmit').isVisible(),'Repeated submit remained enabled.');
 mark('submitted',{claim:c.id,reference});
 await p.t.close();
}
async function capture(x,p,name){
 // No identity, auth, upload, admin console or worklist screenshots.
 await p.t.screenshot({path:path.join(x.folder,name+'.png'),fullPage:true,animations:'disabled'});
}
async function matrixEdit(x,target,reason){
 const {mark,step,owner,code,matrix}=x;
 step('policy '+reason);
 const p=x.panel(await owner.open(code+'.Setup'));
 for(const row of matrix.rows)await p.seen(row.category);
 await p.select(matrix.category);
 const before=target===matrix.temporary?matrix.current:matrix.temporary;
 await until(async()=>Number(await p.field('txtNewLimit').inputValue())===Number(before),'Incorrect initial policy.');
 await p.input('txtNewLimit',target);
 if(target===matrix.temporary){
   await p.denied('SaveLimit','Select a row, enter a limit and give a reason.');
   mark('matrix reason required');
 }
 await p.input('txtReason',reason);await p.click('SaveLimit');
 await p.seen('Approval rule saved.');await p.seen(reason);
 await p.t.close();
 const q=x.panel(await owner.open(code+'.Setup'));
 await q.select(matrix.category);
 await until(async()=>Number(await q.field('txtNewLimit').inputValue())===Number(target),'Matrix update did not persist.');
 await q.seen(reason);
 if(target===matrix.temporary)await capture(x,q,'matrix');
 mark('matrix applied',{category:matrix.category,before,target,reason});
 await q.t.close();
}
async function deny(x){
 const {peer,code,step,mark}=x;
 for(const page of ['Setup','Home']){
   step('peer denial '+page);
   const t=await peer.open(code+'.'+page,{},true);
   await until(async()=>/could not be found|not authori[sz]ed|access denied|do not have rights/i.test(await t.locator('body').innerText()),
     'Expected K2 denial for this page.');
   check(!await t.locator('.runtime-form .view:visible').count(),'An unauthorized View rendered.');
   mark('peer denied',{page});await t.close();
 }
}
async function first(x,c){
 const {mark,step,work,decide,download}=x;
 await submit(x,c);
 step('manager receipt');
 let w=await work('Manager',c.title);
 check(Number(await w.value('outTotal'))===Number(c.total),'Incorrect submitted total.');
 await w.denied('Query','Select the receipt and enter a question.');
 await w.select(c.lines[0].description);
 const bytes=await download(w,'filCopy',c.lines[0]);
 mark('reviewer downloaded receipt',{...bytes,name:c.lines[0].name});
 const ask='Please confirm the rail route.';
 await decide(w,'Manager','Query',1,ask);
 step('manager correction');
 const p=await openTrip(x,c);
 await selectLine(p,c.lines[0]);
 check(!await p.field('btnSubmit').isVisible(),'A second submission was offered.');
 mark('no repeat submit');
 const corrected='Rail to airport';
 await p.input('txtDescription',corrected);
 await p.click('EditLine');await p.seen(corrected);
 await p.t.close();
 w=await work('Correction',c.title);
 await w.seen(ask);
 await w.seen(c.lines[0].description);
 await w.denied('Respond','Explain what changed before replying.');
 mark('frozen original and question');
 const message='The fare was for the train to the airport.';
 await decide(w,'Correction','Respond',1,message);
 step('manager after correction');
 w=await work('Manager',c.title);await w.seen(message);await w.seen(corrected);
 await w.select(corrected);const stored=await download(w,'filCopy',c.lines[0]);
 check(bytes.sha256===stored.sha256,'Receipt changed during correction.');
 mark('edited item retained receipt');
 await decide(w,'Manager','Approve',1);
 step('second reviewer');
 const f=await work('Finance',c.title);
 await f.select(c.lines[1].description);
 const question='Please confirm the baggage charge.';
 await decide(f,'Finance','Query',1,question);
 step('finance correction');
 w=await work('Correction',c.title);await w.seen(question);
 const answer='Confirmed baggage for the visit.';
 await decide(w,'Correction','Respond',1,answer);
 for(const stage of ['Manager','Finance']){
   step(stage+' after finance correction');
   w=await work(stage,c.title);await w.seen(answer);await decide(w,stage,'Approve',1);
 }
}
async function other(x,cases){
 const {mark,step,work,decide}=x;
 const [,low,split,always,lodging]=cases;
 await submit(x,low);
 let w=await work('Manager',low.title);
 check(await w.value('outBasis')==='Manager only','Unexpected route for the lower boundary.');
 await decide(w,'Manager','Approve',2);
 await matrixEdit(x,x.matrix.temporary,'Temporary client event cap');
 await submit(x,split);
 step('check category and restore');
 w=await work('Manager',split.title);
 check(await w.value('outBasis')===x.matrix.category,'Category total did not trigger before the overall rule.');
 mark('threshold applied');
 await matrixEdit(x,x.matrix.current,'Restore standard rates');
 await decide(w,'Manager','Approve',3);
 w=await work('Finance',split.title);
 check(await w.value('outBasis')===x.matrix.category,'Pending policy changed.');
 mark('pending rule retained');
 await decide(w,'Finance','Decline',3);
 await submit(x,always);
 w=await work('Manager',always.title);
 await decide(w,'Manager','Approve',4);
 w=await work('Finance',always.title);
 await w.select(always.lines[0].description);
 const reason='Please confirm asset ownership.';
 await decide(w,'Finance','Query',4,reason);
 w=await work('Correction',always.title);await w.seen(reason);
 await decide(w,'Correction','Withdraw',4);
 await submit(x,lodging);
 for(const stage of ['Manager','Finance']){
   step(stage+' lodging');
   w=await work(stage,lodging.title);
   await decide(w,stage,stage==='Manager'?'Approve':'Decline',5);
 }

}
async function dashboard(x,cases){
 const {spec,code,mark,step}=x;
 step('read closed claims');
 const p=await x.home();
 await p.tab('History');
 const show=async list=>{
   const table=p.t.locator('.grid[name="'+code+'.History"] table.grid-content-table:visible');
   await until(async()=>{
     const labels=(await table.innerText()).replace(/\s+/g,' ');
     return cases.every(c=>labels.includes(c.title)===list.includes(c.id));
   },'Filtered claim list differs from expected.');
 };
 const tools=require('./ChartSelection.cjs');
 const route=tools.chartRoutes(spec,code+'.Home').find(r=>r.field==='Status');
 await p.click('ResetHistory');await show([1,2,3,4,5]);
 await until(async()=>((await tools.plot(p.t,route).textContent())||'').includes('Approved'),'Status chart did not load.');
 await capture(x,p,'history');
 mark('completed history');
 step('chart drill-down');
 await tools.clickCategory(p.t,'Approved',route);await show([1,2]);
 await p.click('ResetHistory');await show([1,2,3,4,5]);mark('status chart and reset');
 await tools.keyboardCategory(p.t,'Withdrawn',route);await show([4]);mark('keyboard filter');
 await p.tab('About');
 check((await p.t.locator('body').innerText()).includes('receipt number'),'Missing quick guide.');
 mark('claimant guide');await p.t.close();
 step('phone layout');
 const phone=await x.home();
 await phone.t.setViewportSize({width:390,height:844});
 await phone.field('btnNew').waitFor();await wait(480);
 await capture(x,phone,'phone');
 const within=async()=>phone.t.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth+2);
 const fits=await within();
 await phone.click('New');
 await phone.field('txtPurpose').fill('Mobile layout check');
 await phone.field('txtCostCentre').fill('C100');
 await capture(x,phone,'phone-entry');
 const entryFits=await within();
 mark('phone layout',{home:fits,entry:entryFits,width:390});
 await phone.t.close();
}
async function reconciliation(x){
 const {peer,code,mark,step}=x;
 step('read payment register');
 const p=x.panel(await peer.open(code+'.Reconcile'));
 const postings=json(path.join(x.folder,'payments.json')).postings;
 for(const item of postings)await p.seen(item.file);
 check(postings.length===2,'Expected two approved exports.');
 mark('payment register',{files:postings.map(p=>p.file)});
 await p.t.close();
}

journey(async state=>{
 const x=await fixture(state);
 const mode=process.argv[6];
 if(mode==='register')return reconciliation(x);
 check(mode==='claims','Choose the test phase.');
 const cases=claims(x);
 await deny(x);await first(x,cases[0]);await other(x,cases);
 await dashboard(x,cases);
}).catch(()=>{console.error('Unable to begin the native expense journey.');process.exitCode=1});
