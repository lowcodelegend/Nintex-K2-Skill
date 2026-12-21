'use strict';
const {journey,check,wait,until,json}=require('./RuntimeChecks.cjs');
const {fixture}=require('./RecordSession.cjs');
const {fit,appearance,nativeFallback}=require('./WorkspaceChecks.cjs');
const path=require('node:path');
journey(async context=>{
 const x=await fixture(context);
 const {owner,peer,home,code,dir,title,name,step,mark,tabName,brief,spec,folder}=x;
 const phase=json(path.join(dir,'solution.json')).applicationDesign.wave||'native';
 const style=Boolean(spec.application.styleProfile);
 const charts=!style || !['personal','pipeline'].includes(json(path.join(dir,'discovery.json')).workspace);
 const capture=(t,screen)=>t.screenshot({path:path.join(folder,phase+'-'+screen+'.png'),scale:'css'});
 step('workspace and personal status');
 const p=await home(owner);
 await p.seen(title);
 await require('./RecordExperience.cjs')(x,p,charts);
 if(brief.exampleCase)await require('./RecordExamples.cjs').switchCases(x,p);
 await appearance(x,p.t,true);
 if(charts)await require('./ChartSelection.cjs').checkProtected(x,p,x.expense?'Approved':'Cancelled');
 for(const width of [1366,768,375]){
  const audit=await fit(p.t,width,style,charts);
  if(style&&await p.t.locator('[data-landing]').count())audit.recordColumns=await require('./WorkspaceChecks.cjs').checkRegister(p.t,width);
  const filter=p.t.getByRole('textbox',{name:/Subject, department or reference/i});
  check(await filter.count()===1&&await filter.isVisible(),'Search needs a visible and accessible label.');
  if(charts&&style&&width===1366){
   const summary=await p.t.evaluate(()=>Array.from(document.querySelectorAll('[data-k2-home] > .row')).filter(r=>r.matches('[data-k2-summary="chart"]')||r.hasAttribute('data-updates')).map(r=>r.offsetTop));
   check(summary.length===audit.chart.count+1,'Expected every chart and the updates list');
   const first=summary.slice(0,3);
   check(Math.max(...first)-Math.min(...first)<3,'Misaligned dashboard row');
  }
  const hint=await filter.evaluate(e=>{
    const s=getComputedStyle(e),canvas=document.createElement('canvas'),ctx=canvas.getContext('2d');
    ctx.font=[s.fontWeight,s.fontSize,s.fontFamily].join(' ');
    const available=e.clientWidth-parseFloat(s.paddingLeft)-parseFloat(s.paddingRight);
    return available>=ctx.measureText('Search term').width-1;
  });
  check(hint,'Clipped search hint on '+width+'px.');
  if(width!==768)await capture(p.t,'home-'+width);
  mark((charts?'home and chart at ':'compact home at ')+width+'px',audit);
 }
 step('scoped navigation and native fields');
 await p.t.emulateMedia({reducedMotion:'reduce'});
 await p.click('New');
 await p.field('txtSubject').waitFor();
 if(style){
  const launch=p.t.getByRole('button',{name:'Open in popup',exact:true});
  await launch.click();
  await until(()=>p.field('txtSubject').evaluate(e=>document.activeElement===e),'Editor focus missing');
  await p.field('txtSubject').fill('Unsubmitted text');
  await p.t.keyboard.press('Escape');
  await launch.waitFor();
  check(await p.field('txtSubject').inputValue()==='Unsubmitted text','Dismissal discarded edits');
  await p.input('txtSubject','');
  mark('popup focus, Escape and preserved native input');
 }
 await appearance(x,p.t,true);
 await fit(p.t,375,style);
 const select=p.t.getByRole('combobox',{name:/^Priority.*Normal/i});
 await select.scrollIntoViewIfNeeded();
 await wait(220);
 const before=await select.boundingBox();
 await select.click();
 await p.txt('Critical').waitFor();
 const option=await p.txt('Critical').boundingBox();
 const after=await select.boundingBox();
 check(option&&after&&option.y>=0&&option.y+option.height<=870&&Math.abs(before.y-after.y)<5,'Scroll jump or clipped priority options.');
 await p.txt('High').click();
 await p.field('txtImpact').waitFor();
 await p.error('Save',/Enter a subject, department and description/);
 await wait(410);
 await capture(p.t,'entry-375');
 await p.tab('Home');await p.open();
 await p.equals('lblStatus',x.expense?'Approved':'Cancelled');
 await p.tab('Progress');
 await p.seen(x.expense?x.stages.approval:x.stages.review);
 await appearance(x,p.t,true);
 await p.tab(tabName);
 await p.tab('Documents');
 await p.seen(x.filename);
 await p.tab('History');
 await p.seen(x.expense?'Approve':'Cancel');
 await p.tab('Home');await p.t.close();
 mark('record read, mobile validation, reduced motion dropdown, history, stages and files');
 step('role denial on styled pages');
 const restricted=await home(peer);
 await appearance(x,restricted.t,true);
 check(!await restricted.has(title)&&!await restricted.field('btnNew').isVisible(),'Peer saw an unassigned record or submitter action.');
 if(!x.expense){
   check(!await restricted.field('btnSetup').isVisible(),'Reviewer received setup controls.');
   const no=await peer.open(code+'.Setup',{},true);
   await until(async()=>/not authorized|authorized to run|permission|access denied/i.test(await no.locator('body').innerText()),'Expected denied setup URL.');
   await no.close();
   const yes=await owner.open(code+'.Setup');await appearance(x,yes,false);
   await yes.locator('[name=btnCalendar]:visible').waitFor();await yes.close();
 }
 await restricted.t.close();
 mark('intended visibility and manager authorization');
 if(style)await nativeFallback(x);
 if(x.expense)await require('./ExpenseReport.cjs').inspectAmounts(x,capture);
 if(spec.application.forms.some(f=>f.name===code+'.Schedule')){
  step('paired schedule views');
  for(const user of [owner,peer]){
   const page=await user.open(code+'.Schedule');
   const sheet=x.panel(page);
   await appearance(x,page,false);
   if(user===owner){
    await sheet.seen(x.sample.independent+' (Completed, round 1)');
    check(await page.locator('span.runtime-list-item:visible').filter({hasText:title}).count()===6,'Calendar count changed.');
   }else{
    await sheet.seen('No items to display');check(!await sheet.has(title),'Unauthorized calendar item.');
   }
   if(phase==='control'){
     const {inspectGantt}=require('./WorkspaceGantt.cjs');
     await inspectGantt(x,page,user===owner,capture);
   }else if(user===owner){
     await fit(page,1366,style);await capture(page,'schedule');
   }
   await page.close();
  }
  mark('retained the native schedule and zero unassigned rows');
 }
}).catch(()=>{console.error('Cannot start the inspection.');process.exitCode=1});
