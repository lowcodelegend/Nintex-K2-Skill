'use strict';
const {until,check,wait}=require('./RuntimeChecks.cjs');
const path=require('node:path');
async function schedule(x,populated){
 const {spec,step,mark,owner,peer,panel,home,title,code,folder}=x;
 const name=code+'.Schedule';
 if(!spec.application.forms.some(f=>f.name===name))return;
 step('native schedule navigation and scoping');
 for(const who of [owner,peer]){
   const p=await home(who);
   await p.click('Schedule');
   await p.t.waitForURL(u=>u.pathname.endsWith('/Form/'+name+'/'),{timeout:12000});
   const sheet=panel(p.t);
   await sheet.field('btnCalendarBack').waitFor();
   if(await sheet.field('lblDeadlineHelp').count()){
    check(/60/.test(await sheet.field('lblWindow').innerText())&&/Progress.*Tasks/.test(await sheet.field('lblDeadlineHelp').innerText()),
      'Explain report scope and next action');
   }
   await who.verify(sheet.t);
   const guide=spec.application.views.find(v=>v.name===code+'.Schedule overview')?.commandPanel?.rows
      .flatMap(row=>row.cells).find(c=>c.name==='lblCalendarGuide')?.label;
   check(guide&&/Pending.*Progress/.test(guide),'Native schedule must explain pending stages');
   await sheet.seen(guide);
   const expected=populated&&who===owner?6:0;
   const rows=sheet.t.locator('span.runtime-list-item:visible').filter({hasText:title});
   if(expected){
     await until(async()=>await rows.count()===expected,'Calendar and assigned stages differ.');
     await sheet.seen(x.sample.independent+' (Completed, round 1)');
     await sheet.seen(x.stages.review+' (Cancelled, round 2)');
     await sheet.t.screenshot({path:path.join(folder,'native-schedule.png'),scale:'css'});
   }else{
     await sheet.seen('No items to display');
     await wait(450);
     check(!await sheet.t.locator('span.runtime-list-item:visible').count()&&!await sheet.has(title),'Unexpected schedule rows.');
   }
   await sheet.click('CalendarBack');
   await p.t.waitForURL(u=>u.pathname.endsWith('/Form/'+code+'.Home/'),{timeout:12000});
   await p.ready();await who.verify(p.t);
   await p.t.close();
 }
 mark('native work schedule, back link and filtered stage count',{owner:populated?6:0,peer:0});
}
module.exports={schedule};
