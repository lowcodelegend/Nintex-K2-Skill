// Shared by the generated application journeys. Never read cookies, tokens or login fields.
'use strict';
const fs=require('node:fs'),path=require('node:path');
const {chromium}=require('playwright-core');
const json=file=>JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,''));
const wait=ms=>new Promise(r=>setTimeout(r,ms));
function check(ok,message){if(!ok)throw Error(message)}
async function until(fn,message,ms=12500){
  const end=Date.now()+ms;
  while(Date.now()<end){if(await fn())return;await wait(110)}
  throw Error(message);
}
async function journey(run){
 const [dir,accounts,out,confirmation]=process.argv.slice(2);
 check(confirmation==='confirm','Confirm writes to a new synthetic deployment.');
 const spec=json(path.join(dir,'forms.json')),code=spec.application.solutionCode;
 const contract=json(path.join(dir,'trial.json'));
 const users=json(accounts);
 check(/^[A-Z]{3,4}$/.test(code)&&contract.synthetic===true&&contract.code===code&&
   spec.application.rootCategoryPath.split('\\').pop().startsWith(code+'.'),'Unexpected fixture.');
 const root=new URL(spec.verification.runtimeBaseUrl.replace(/\/+$/,'')+'/');
 check(root.protocol==='https:' && !root.username && !root.password && !root.search && !root.hash && /\/Runtime\/$/i.test(root.pathname),'Untrusted Runtime URL.');
 check(!fs.existsSync(out),'Use a fresh evidence file.');
 const sessions=new Map(),opened=[],evidence={schema:1,code,journey:contract.kind,started:new Date().toISOString(),passed:[],complete:false};
 let stage='session';
 const save=()=>fs.writeFileSync(out,JSON.stringify(evidence,null,2)+'\n');
 const mark=(event,detail={})=>{evidence.passed.push({event,...detail});save();console.log('PASS '+event)};
 const renew=require('./RuntimeRenewal.cjs').renewReads({dir,accounts,code,root,
   session:key=>sessions.has(key),report:key=>mark('approved renewal for a Runtime read',{account:key})});
 async function as(key){
   if(sessions.has(key))return sessions.get(key);
   const who=key==='owner'?'attended-dev':'attended-peer';
   const principal=users[key];
   check(['owner','peer'].includes(key)&&typeof principal==='string'&&/^[^:\s]+:.+/.test(principal),'Expected a qualified test account.');
   if(key==='peer')check(principal.toLowerCase()!==users.owner.toLowerCase(),'Use a distinct peer identity.');
   const base=path.join(process.env.LOCALAPPDATA,'K2Skills');
   const s=json(path.join(base,'Sessions',who+'.json'));
   check(s.runtimeOrigin===root.origin && s.profilePath.toLowerCase()===path.join(base,'BrowserProfiles',who).toLowerCase() &&
      s.port===(key==='owner'?9346:9347),'Session belongs to another environment.');
   const bridge=await chromium.connectOverCDP('http://127.0.0.1:'+s.port,{timeout:5000});
   const context=bridge.contexts()[0];
   const safe=t=>t.url().startsWith(root.href);
   const verify=async t=>{
     check(safe(t),'Sign in manually in the dedicated Edge window first.');
     // Operator preflight only. Authorization must run on the server.
     await t.waitForFunction(()=>Boolean(window.SourceCode?.Forms?.Settings?.User?.FQN),null,{timeout:12000});
     check(safe(t)&&await t.evaluate(expected=>window.SourceCode?.Forms?.Settings?.User?.FQN?.toLowerCase()===expected.toLowerCase(),principal),
       'Dedicated Runtime identity did not match the expected principal.');
   };
   const open=async(name,params={},deny=false)=>{
     check(spec.application.forms.some(f=>f.name===name)&&name.startsWith(code+'.'),'Outside the trial.');
     const url=new URL('Form/'+encodeURIComponent(name)+'/',root);
     url.search=new URLSearchParams(params);
     const t=await context.newPage();opened.push(t);
     t.setDefaultTimeout(7500);
     await t.goto(url.href,{waitUntil:'domcontentloaded',timeout:45000});
     if(!safe(t)&&await renew(t,url,key)){
       await t.goto(url.href,{waitUntil:'domcontentloaded',timeout:45000});
     }
     check(safe(t),'Authentication expired or needs attendance. Never retry a rejected login or repeat a pending write.');
     if(deny)return t;
     await t.locator('.runtime-form .view:visible').first().waitFor({timeout:18000});
     await verify(t);
     await t.waitForTimeout(450);
     return t;
   };
   const task=async(source,launch,screen='Task')=>{
     check(screen==='Task'||(contract.kind==='smartbox-expenses'&&['Manager','Finance','Correction'].includes(screen)
       &&spec.application.forms.some(f=>f.name===code+'.'+screen)),'Unknown task page.');
     check(opened.includes(source),'Unowned launch source.');
     const previous=new Set(context.pages());
     const popup=source.waitForEvent('popup',{timeout:12500}).catch(()=>null);
     await launch();
     const t=await popup;
     check(t && !previous.has(t),'Expected a new task window.');
     opened.push(t);
     t.setDefaultTimeout(8000);
     const pathName=new URL('Form/'+code+'.'+screen+'/',root).pathname;
     await t.waitForURL(u=>u.origin===root.origin&&u.pathname===pathName,{timeout:18000,waitUntil:'domcontentloaded'})
       .catch(()=>{throw Error('Task window changed. Check authentication and current allocation before continuing.')});
     check(await t.opener()===source,'Unexpected task opener.');
     await t.locator('.runtime-form .view:visible').first().waitFor({timeout:17000});
     await verify(t);
     return t;
   };
   const client={bridge,open,verify,task,principal};sessions.set(key,client);
   // An unrelated, discarded tab can block CDP evaluation indefinitely and can show
   // stale identity state. Only inspect new pages opened for this project.
   const probe=await open(code+(key==='peer'&&contract.kind==='smartbox-expenses'?'.Desk':'.Home'));
   await probe.close();
   mark(key+' identity');
   return client;
 }
 try{
   save();
   await run({dir,spec,code,contract,as,mark,step:name=>{stage=name},folder:path.dirname(out)});
   evidence.complete=true;evidence.finished=new Date().toISOString();save();
 }catch(e){
   evidence.stoppedAt=stage;save();
   // Avoid serializing arbitrary page contents or login redirects into test logs.
   const reason=e.name==='TimeoutError'?'UI timeout '+(e.stack.match(/(?:register-journey|register-editors|register-style|RegisterList|register-pages|record-pages|record-journey|record-escalation|record-intake|RecordSession|RuntimeChecks|RecordInvestigation|RecordExpense|expense-journey|ExpensePanel).cjs:[0-9:]+/)||[''])[0]:(e.message||'unknown').split('\n')[0].replace(/https?:\/\/\S+/g,'[url]').slice(0,158);
   console.error('STOP '+stage+' — '+reason);process.exitCode=1;
 }finally{
   for(const t of opened.reverse())if(!t.isClosed())await t.close().catch(()=>{});
   for(const s of sessions.values())await s.bridge.close().catch(()=>{});
 }
}
module.exports={journey,check,until,wait,json};
