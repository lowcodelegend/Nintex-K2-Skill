'use strict';
// A fresh read of an allowed landing page distinguishes an open, expired tab from a usable signed-in session.
// Never print a URL, read credentials or transfer browser state.
const {chromium}=require('playwright-core');
const {json,check}=require('./RuntimeChecks.cjs');
const {bind}=require('./K2EdgeAutofill.cjs');
const path=require('node:path');
async function status(port,forms,accounts,key,mode){
  const spec=json(forms),users=json(accounts),code=spec.application.solutionCode;
  check(/^[A-Z]{3,4}$/.test(code)&&spec.application.forms.some(f=>f.name===code+'.Home'),'Home');
  check(key==='owner'&&port==='9346'||key==='peer'&&port==='9347','Profile');
  check([users.owner,users.peer].every(p=>typeof p==='string'&&/^[^:\s]+:.+$/.test(p))&&
      users.owner.toLowerCase()!==users.peer.toLowerCase(),'Accounts');
  const root=new URL(spec.verification.runtimeBaseUrl);
  check(root.protocol==='https:'&&!root.username&&!root.password&&!root.search&&!root.hash&&/^\/Runtime\/?$/i.test(root.pathname),'Origin');
  const trial=path.join(path.dirname(forms),'trial.json');
  const desk=key==='peer'&&spec.application.forms.some(f=>f.name===code+'.Desk')&&
     require('node:fs').existsSync(trial)&&json(trial).kind==='smartbox-expenses';
  const url=new URL('/Runtime/Form/'+code+(desk?'.Desk/':'.Home/'),root);
  const bridge=await chromium.connectOverCDP('http://127.0.0.1:'+port,{timeout:6000});
  let page,home;
  try{
    page=await bridge.contexts()[0].newPage();
    home=require('./RuntimeHome.cjs').observeHome(page,url);
    const response=await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:35000});
    if(!response?.ok())return 'unavailable';
    const current=new URL(page.url());
    if(current.href!==url.href){
      if(mode!=='saved')return 'attend';
      const approved=bind(json(path.join(process.env.LOCALAPPDATA,'K2Skills','Keycloak.json')));
      if(!approved.login(current)||new URL(approved.landing).origin!==url.origin)return 'attend';
      if(await page.locator('#input-error,.alert-error,[aria-invalid=true],#otp,input[autocomplete=one-time-code]').count())return 'attend';
      return 'expired';
    }
    await home.wait();
    // A visible server-rendered View may precede client Settings on a cold Style Profile.
    // Never retry an actual mismatch or infer identity from the page title or a stale tab.
    try{
      await page.waitForFunction(()=>Boolean(window.SourceCode?.Forms?.Settings?.User?.FQN),null,{timeout:12000});
    }catch{return page.url()===url.href?'unavailable':'attend'}
    if(page.url()!==url.href)return 'attend';
    return await page.evaluate(q=>window.SourceCode?.Forms?.Settings?.User?.FQN?.toLowerCase()===q.toLowerCase(),users[key])?'ready':'wrong-account';
  }finally{
    if(home)home.stop();
    if(page&&!page.isClosed())await page.close().catch(()=>{});
    await bridge.close();
  }
}
module.exports={status};
if(require.main===module)status(...process.argv.slice(2)).then(r=>console.log(r),()=>console.log('unavailable'));
