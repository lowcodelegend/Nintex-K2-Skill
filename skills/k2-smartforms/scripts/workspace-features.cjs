// Focused UI smoke on a fresh synthetic Home tab. No workflow, record or deployment writes.
'use strict';
const {journey,check,until,wait,json}=require('./RuntimeChecks.cjs');
const path=require('node:path');
journey(async x=>{
 const d=json(path.join(x.dir,'brief.json')).applicationDesign;
 const preview=d.roleSwitcher==='superusers', bilingual=d.languages==='en-ar';
 check(x.spec.application.styleProfile&&(preview||bilingual),'Select a published demo with workspace features');
 for(const key of preview?['owner','peer']:['owner']){
  x.step('workspace '+key);
  const user=await x.as(key),page=await user.open(x.code+'.Home');
  const picker=name=>page.locator('[data-picker="'+name+'"]');
  const role=picker('Role'),language=picker('Language');
  await page.locator('[data-landing]').waitFor();
  const initial=bilingual?await language.inputValue():null;
  const lang=async value=>{
   await language.selectOption(value);
   await until(()=>page.locator('.runtime-form').evaluate((f,v)=>f.lang===v&&f.dir===(v==='ar'?'rtl':'ltr'),value),'Wrong language or direction');
  };
  try{
   if(bilingual)await lang('en');
   if(preview){
    const flag=page.locator('[name="dlbCanSwitch"]');
    await until(async()=>/^(true|false|0|1)$/i.test((await flag.textContent()).trim()),'No trusted preview result');
    const granted=/^(true|1)$/i.test((await flag.textContent()).trim());
    check(granted===(key==='owner')&&await role.count()===Number(granted),'Unexpected Superuser result');
    if(granted){
     const session=await page.locator('[data-k2-identity]').textContent();
     for(const [value,tab] of [['personal','Home'],['pipeline','Tasks'],['operations','Home'],['','Home']]){
      await role.selectOption(value);
      await until(async()=>await page.locator('a.tab.selected').first().getAttribute('data-original-tab')===tab,'Wrong destination '+value);
      check(await page.locator('[data-landing]').getAttribute('data-preview')===value,'Stale preview');
      if(value==='personal')check(!await page.locator('[name="btnSetup"]:visible').count()&&await page.locator('[name="btnNew"]:visible').count()===1,'Requester actions');
      check((await page.locator('[data-k2-identity]').textContent())===session,'Session identity changed');
     }
    }
    x.mark(granted?'Superuser switched layouts with unchanged identity':'ordinary reviewer has no role selector');
   }
   const definitions=x.spec.application;
   const has=name=>definitions.forms.some(form=>form.name===x.code+'.'+name);
   const start=definitions.views.find(v=>v.name===x.code+'.Start');
   const pages=start?.commandPanel?.rows?.[0]?.cells?.filter(c=>c.kind==='Button'&&
    ['btnSetup','btnSchedule','btnInsights'].includes(c.name))||[];
   if(pages.length){
    const nav=page.locator('[data-k2-pages]');
    for(const entry of pages){
     const target=entry.name.slice(3);
     check(has(target),'Missing page '+target);
     const action=nav.locator('[name="'+entry.name+'"]');
     await action.waitFor({state:'attached'});
     const allowed=target!=='Setup'||key==='owner';
     check(await action.isVisible()===allowed,'Incorrect page visibility for '+target);
     check(await page.locator('[name="'+entry.name+'"]').count()===1,'Duplicate page action '+target);
    }
    if(has('Setup')&&key==='peer'){
     const denied=await user.open(x.code+'.Setup',{},true);
     try{
      await until(async()=>/not authorized|authorized to run|permission|access denied/i.test(await denied.locator('body').innerText())&&
        (await denied.locator('body').innerText()).includes(x.code+'.Setup'),'Settings URL denial missing');
      check(!await denied.locator('[name="btnCalendar"],[name="txtStepName"]').count(),'Settings content leaked');
     }finally{await denied.close()}
    }
    x.mark('Native report navigation and manager-only Settings visibility',{key});
   }
   if(bilingual){
    await lang('ar');
    check((await page.locator('.tab-text').first().innerText()).trim()==='الرئيسية','Untranslated Home');
    for(const width of [1366,390]){
     await page.setViewportSize({width,height:920});await wait(550);
     check(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+2),'RTL overflow at '+width);
     if(key==='owner'){
       await require('./WorkspaceChecks.cjs').checkRegister(page,width);
       await page.evaluate(()=>window.scrollTo(0,0));
     }
     if(key==='owner')await page.screenshot({path:path.join(x.folder,'home-ar-'+width+'.png')});
    }
    if(await page.locator('[name="lblHandoff"]').count()){
     // Visit About before loading a record. Verify only the generated labels.
     const tab=name=>page.locator('a[data-original-tab="'+name+'"]');
     const guide=page.locator('[data-application-guide]');
     const label=name=>guide.locator('[name="'+name+'"]');
     await page.setViewportSize({width:1366,height:920});
     await tab('About').click();
     await label('lblStop').waitFor();
     check(await label('lblStop').getAttribute('role')==='heading','Solo stop point needs a heading');
     for(const name of ['lblTour','lblStop','lblHandoff','lblTerms','lblRoute']){
      check(/\p{Script=Arabic}/u.test(await label(name).innerText()),'Arabic guide missing '+name);
     }
     await page.setViewportSize({width:390,height:920});await wait(480);
     check(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+2),'About overflow on phone');
     if(key==='owner')await page.screenshot({path:path.join(x.folder,'about-ar-390.png'),fullPage:true});
     await lang('en');
     await until(async()=>/different eligible reviewer/.test(await label('lblHandoff').innerText()),'Handoff did not return to English');
     check((await label('lblStop').innerText()).trim()==='Stop at Draft for a solo trial','Wrong solo stop point');
     if(pages.length){
      check((await label('lblTour').innerText()).includes('Stage deadlines')===has('Schedule'),'About does not match Schedule');
      for(const [target,name,caption] of [['Setup','lblPolicyTour','Settings'],['Insights','lblReportTour','Spending report']]){
       check(await label(name).count()===Number(has(target)),'About does not match '+target);
       if(has(target))check((await label(name).innerText()).includes(caption),'Missing guide reference to '+caption);
      }
      if(has('Setup'))check(/future submissions/.test(await label('lblPolicyTour').innerText()),'Missing distinction between Settings and Progress');
     }
     await page.setViewportSize({width:1366,height:920});
     await tab('Home').click();await lang('ar');
     await page.setViewportSize({width:390,height:920});
     x.mark('Bilingual About, solo draft limit and two-person handoff',{key});
    }
    if(key==='owner'){
     await page.locator('[name="btnNew"]:visible').click();
     const save=page.locator('[name="btnSave"]:visible');
     await save.waitFor();
     check((await save.innerText()).trim()==='حفظ مسودة','Missing intake translation');
    }
    await lang('en');
    check((await page.locator('.tab-text').first().innerText()).trim()==='Home','Language restoration failed');
    x.mark('English and Arabic, RTL and phone width',{key});
   }
  }finally{if(bilingual&&!page.isClosed())await lang(initial)}
 }
});
