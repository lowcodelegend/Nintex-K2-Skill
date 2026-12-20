'use strict';
const path=require('node:path');
const {journey,json,check,wait,until}=require('./RuntimeChecks.cjs');
const {fixture}=require('./RecordSession.cjs');
journey(async state=>{
 const x=await fixture(state);
 const {expense,code,folder,run,owner,peer,home,title,step,mark}=x;
 const ticket=json(path.join(folder,'window.json'));
 check(expense&&ticket.scenario===run.id&&ticket.code===code&&ticket.extra===103&&/^Rows[a-f0-9]{12}$/.test(ticket.token),'Invalid paging fixture');
 const series=Array.from({length:103},(_,n)=>ticket.token+' '+String(n+1).padStart(3,'0'));
 const reference=[...series,title,title+' correction'];
 const a=await home(owner),b=await home(peer);
 const list=p=>p.t.locator('.view').filter({has:p.t.getByText('Open a record',{exact:true})}).last();
 const rows=async p=>(await list(p).locator('.grid-content-cell-wrapper:visible span.runtime-list-item').allTextContents()).filter(v=>reference.includes(v));
 const count=async(p,n)=>until(async()=> (await rows(p)).length===n,'Wrong number of matching rows ('+n+')');
 const only=async(p,title)=>until(async()=>{const r=await rows(p);return r.length===1&&r[0]===title},'Expected one specific record');
 const empty=async p=>until(()=>list(p).getByText('No items to display',{exact:true}).first().isVisible(),'Expected an empty list');
 const find=async(p,text)=>{await p.input('txtFind',text);await p.click('Find');await wait(410)};
 const pager=side=>list(a).locator('a.paging-'+side+':visible').first();
 step('bounded first page');
 await count(a,10);
 check(!await list(a).locator('.filterContainer:visible').count(),'Unexpected native filter strip');
 await empty(b);
 const unique=new Set();
 for(let i=0;i<11;i++){
  step('authorized page '+(i+1));
  if(i){await pager('right').click();await wait(280)}
  await until(async()=>{
   const page=await rows(a);
   return page.length===(i===10?5:10)&&!page.some(item=>unique.has(item));
  },'Repeated or truncated results at page '+(i+1));
  (await rows(a)).forEach(r=>unique.add(r));
 }
 check(unique.size===105&&reference.every(r=>unique.has(r)),'Missing items after the former cap');
 check((await pager('right').getAttribute('class')).includes('disabled'),'Expected the last page');
 mark('eleven pages, all 105 authorized records and last boundary');
 step('search from the last page');
 await find(a,series[0]);await only(a,series[0]);
 await find(a,'%[_]');await empty(a);
 await find(a,ticket.token);await count(a,10);
 await find(a,'No match '+run.id);await empty(a);
 await a.select('Approved');await only(a,title);
 check((await a.field('txtFind').inputValue())===''||await a.field('txtFind').evaluate(e=>e.classList.contains('watermark')),
  'Status selection left stale search text');
 await find(a,series[1]);await only(a,series[1]);
 await a.refresh();await count(a,10);
 mark('search resets paging, literal term, status and show-all');
 step('peer denial');
 for(const key of [ticket.token,series[0],'1']){
  await find(b,key);await empty(b);
  check(!(await rows(b)).length,'Unauthorized query returned a record');
 }
 mark('peer denied by term and key');
 step('open the original claim');
 await find(a,'Site visit');await count(a,2);
 await a.open();await a.equals('lblStatus','Approved');
 mark('older approved item opened after reset');
}).catch(()=>{console.error('Unable to start protected register paging checks.');process.exitCode=1});
