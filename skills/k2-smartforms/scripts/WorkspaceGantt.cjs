'use strict';
const {check,wait,until}=require('./RuntimeChecks.cjs');
const {fit}=require('./WorkspaceChecks.cjs');
async function inspectGantt(x,page,authorized,capture){
 const {code,spec,title,mark,step}=x;
 const tag=code.toLowerCase()+'-case-gantt';
 const expected=authorized?6:0;
 step('checking the '+(authorized?'assigned':'restricted')+' schedule');
 const h=page.locator(tag);
 await h.waitFor({state:'visible',timeout:18000});
 await h.scrollIntoViewIfNeeded();
 const rows=h.locator('button.task');
 const ready=async()=>h.evaluate(el=>el.LoadOnVisible&&el._loaded&&!el._busy&&
   el.shadowRoot?.querySelector('.board')?.getAttribute('aria-busy')==='false');
 await until(ready,'The control did not receive an authorized list response.',32000);
 const audit=async()=>h.evaluate((el,{title,expected})=>{
   const q=s=>el.shadowRoot.querySelector(s),items=[...el.shadowRoot.querySelectorAll('.task')];
   const read=(r,k)=>r?.[k]?.Value??r?.[k]??r?.[k.toLowerCase()];
   const day=n=>new Date(String(n).slice(0,10)+'T00:00:00Z').getTime()/86400000;
   const data=el.Data.map(r=>({id:String(read(r,'ActivityId')),name:String(read(r,'TaskName')),
     subject:read(r,'Subject'),start:day(read(r,'StartDate')),end:day(read(r,'EndDate')),pct:+read(r,'Progress')}));
   data.sort((a,b)=>a.start-b.start||a.end-b.end);
   const first=data[0]?.start,last=Math.max(...data.map(r=>r.end)),span=last-first+1;
   const near=(p,n)=>Math.abs(parseFloat(p)-n)<.001;
   return {expected,source:data.length,buttons:items.length,styled:!el._styleFailure&&
     (items.length?getComputedStyle(items[0]).display==='grid':!!q('.empty')),
     correct:items.length===data.length&&items.every((b,i)=>{
      const r=data[i],bar=b.querySelector('.bar'),progress=b.querySelector('.progress');
      return r.subject===title&&b.textContent.includes(r.name)&&near(bar.style.insetInlineStart,(r.start-first)*100/span)&&
        near(bar.style.width,(r.end-r.start+1)*100/span)&&near(progress.style.width,r.pct)&&r.id&&
        b.querySelector('small').textContent.includes(String(new Date(r.start*86400000).getUTCFullYear()));
     }),
     clean:!q('.notice,.late')&&!el.shadowRoot.textContent.includes('unavailable')&&
       (expected>0||!!q('.empty')&&!el.shadowRoot.textContent.includes(title)),
     firstId:data[0]?.id};
 },{title,expected});
 const compare=a=>check(a.expected===a.source&&a.source===a.buttons&&a.correct&&a.styled&&a.clean,'Gantt rows, dates, progress or scope changed.');
 const initial=await audit();compare(initial);
 await h.evaluate(el=>{
   el._testEvents={selected:[],requests:0};
   el.addEventListener('Changed',()=>el._testEvents.selected.push(el.Value));
   el.addEventListener('LoadRequested',()=>el._testEvents.requests++);
 });
 if(authorized){
  await page.emulateMedia({reducedMotion:'reduce'});
  for(const width of [1366,768,375]){
   await fit(page,width,!!spec.application.styleProfile);
   await h.scrollIntoViewIfNeeded();
   const fits=await h.evaluate(el=>[...el.shadowRoot.querySelectorAll('.board,.task')].every(n=>n.scrollWidth<=n.clientWidth+1));
   check(fits,'The schedule overflowed at '+width+'px.');
   if(width!==768)await capture(page,'schedule-'+width);
  }
  step('Gantt selection and keyboard focus');
  await h.locator('.scroll').focus();await page.keyboard.press('Tab');
  check(await rows.first().evaluate(b=>b.getRootNode().activeElement===b),'Tab missed the first stage.');
  await page.keyboard.press('Enter');await page.keyboard.press('Space');
  check(await h.evaluate((el,id)=>el.Value===id&&el._testEvents.selected.length===1&&el._testEvents.selected[0]===id,initial.firstId)
    &&await rows.first().getAttribute('aria-pressed')==='true','Changed or Value mismatch.');
 }
 step('checking scheduled work after an explicit refresh');
 await h.locator('button.refresh').click();
 await until(ready,'Refresh did not finish.',32000);
 await wait(300);
 check(await h.evaluate(el=>!el.Value&&el._testEvents.requests===1),'Refresh retained selection or repeated a request.');
 compare(await audit());
 mark(authorized?'schedule dates, progress, row scope, keyboard and repeat selection':'empty schedule, no hidden rows',{count:expected,refreshes:1});
}
module.exports={inspectGantt};
