'use strict';
// Private, one-command-at-a-time K2 Runtime observer. No candidate JS, arbitrary selectors or URLs.
// Only approved, dedicated Edge profiles. The per-model workspaces never contain this program.
const fs=require('node:fs'), path=require('node:path'), crypto=require('node:crypto');
const {execFile}=require('node:child_process'), {promisify}=require('node:util');
const readline=require('node:readline');
const {chromium}=require('playwright-core');
const [folder,scripts,accounts,mode]=process.argv.slice(2);
const load=p=>JSON.parse(fs.readFileSync(p,'utf8').replace(/^\uFEFF/,''));
const get=n=>load(path.join(folder,n+'.json'));
const spec=get('forms'), ui=get('ui'), trial=get('trial'), code=spec.application.solutionCode;
const people=load(accounts);
const root=new URL(spec.verification.runtimeBaseUrl.replace(/\/+$/,'')+'/');
const cache=path.join(process.env.LOCALAPPDATA,'K2Skills');
const {bind}=require(path.join(scripts,'K2EdgeAutofill.cjs'));
const approved=mode==='saved'?bind(load(path.join(cache,'Keycloak.json'))):null;
const {clickCategory,keyboardCategory}=require(path.join(scripts,'ChartSelection.cjs'));
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const clients=new Map(), opened=new Set(), checked=new Set(), renewed=new Set();
const output=path.join(folder,'evidence');
let t=null,page=null,user=null;
class StepError extends Error {}
function check(test,reason){if(!test)throw new StepError(reason)}
function same(p){return p.url().startsWith(root.href)}
function name(value){return '[name='+JSON.stringify(value)+']'}
const visible=locator=>locator.filter({visible:true}).first();
const byName=(p,n)=>visible(p.locator(name(n)));
async function until(fn,why,ms=7000){
 const end=Date.now()+ms;
 while(Date.now()<end){if(await fn())return;await wait(160)}
 throw new StepError(why);
}
async function render(p){
 check(same(p),'session changed');
 await p.locator('.runtime-form .view:visible,.runtime-form .ControlPack-Worklist:visible').first().waitFor({timeout:25000});
}
async function verify(p,who){
 check(same(p),'session changed');
 await p.waitForFunction(()=>Boolean(window.SourceCode?.Forms?.Settings?.User?.FQN),null,{timeout:12000});
 check(same(p)&&await p.evaluate(expected=>window.SourceCode.Forms.Settings.User.FQN.toLowerCase()===expected.toLowerCase(),
      people[who]),'wrong Runtime identity');
 checked.add(who);
}
async function client(who){
 check(['owner','peer'].includes(who),'invalid profile');
 if(clients.has(who))return clients.get(who);
 const label=who==='owner'?'attended-dev':'attended-peer';
 const s=load(path.join(cache,'Sessions',label+'.json'));
 check(s.runtimeOrigin===root.origin&&s.port===(who==='owner'?9346:9347)&&
    s.profilePath.toLowerCase()===path.join(cache,'BrowserProfiles',label).toLowerCase(),'unexpected Edge session');
 const bridge=await chromium.connectOverCDP('http://127.0.0.1:'+s.port,{timeout:6500});
 clients.set(who,bridge);
 return bridge;
}
async function renew(who,p){
 // Never replay a click, submit an error screen, attempt MFA, or send credentials to the model.
 if(!approved||renewed.has(who)||!approved.login(new URL(p.url()))||await p.locator(
    '#input-error,.alert-error,[aria-invalid=true],#otp,input[autocomplete=one-time-code]').count())return false;
 renewed.add(who);
 const shell=path.join(process.env.ProgramFiles,'PowerShell','7','pwsh.exe');
 const {stdout}=await promisify(execFile)(shell,['-NoProfile','-NonInteractive','-Command',
    '& $env:K2_SAVED_HELPER -Which $env:K2_WHO -UseSavedSignIn | ForEach-Object { $_.ready }'],
    {env:{...process.env,K2_SAVED_HELPER:path.join(scripts,'Start-K2SavedSignIn.ps1'),K2_WHO:who},
    windowsHide:true,timeout:95000,maxBuffer:32768});
 return stdout.trim()==='True'&&!p.isClosed()&&approved.login(new URL(p.url()));
}
function urlFor(pageKey){
 const key=ui[pageKey]?.form;
 check(key&&key.startsWith(code+'.')&&spec.application.forms.some(f=>f.name===key),'missing Form locator');
 return new URL('Form/'+encodeURIComponent(key)+'/',root);
}
async function close(){
 if(t&&!t.isClosed())await t.close().catch(()=>{});
 opened.delete(t); t=null; page=null;
}
async function tab(caption){
 if(!caption)return;
 const link=t.locator('.tab-text:visible').filter({hasText:new RegExp('^'+caption.replace(/[.*+?^$()|[\]\\]/g,'\\$&')+'$')});
 await link.first().waitFor({timeout:6000});
 check(await link.count()===1,'ambiguous tab');
 await link.click();await wait(350);
}
async function open(who,key,denied=false,phone=false){
 const url=urlFor(key);
 await close();
 const bridge=await client(who);
 user=who;page=key;t=await bridge.contexts()[0].newPage();opened.add(t);
 t.setDefaultTimeout(6500);
 if(phone)await t.setViewportSize({width:390,height:844});
 const go=()=>t.goto(url.href,{waitUntil:'domcontentloaded',timeout:45000});
 let response=await go();
 if(!same(t)&&await renew(who,t))response=await go();
 check(same(t),'session expired or attendance required');
 check(t.url()===url.href,'unexpected project URL');
 if(denied){
  check(checked.has(who),'unverified denial identity');
  await until(async()=>/could not be found|not authori[sz]ed|access denied|do not have rights|do not have permission/i.test(
    await t.locator('body').innerText())||await t.locator('.runtime-form .view:visible').count(),'unclear access result',16000);
  const result=!(await t.locator('.runtime-form .view:visible').count());
  return {denied:result};
 }
 check(response?.ok(),'Runtime response error');
 await render(t);await verify(t,who);await wait(400);await tab(ui[key].tab);
 return {identity:who,form:ui[key].form,renewed:renewed.has(who)};
}
function locator(key,section=page){
 const data=ui[section]?.[key];
 const item=typeof data==='string'?{name:data}:data;
 check(item&&typeof item.name==='string','missing locator '+section+'.'+key);
 return item;
}
async function field(key,section=page){
 const item=locator(key,section);
 if(item.tab&&!await byName(t,item.name).isVisible())await tab(item.tab);
 return byName(t,item.name);
}
function grid(key,section=page){
 const item=locator(key,section);
 return visible(t.locator('.grid'+name(item.name)));
}
async function click(key,section=page){
 await verify(t,user);
 const target=await field(key,section);
 await target.click();await wait(450);
 if(t.isClosed())return {closed:true};
 check(same(t),'page left Runtime after action');
 const yes=visible(t.getByText(/^(Yes|Confirm)$/i,{exact:true}));
 if(await yes.isVisible()){await yes.click();await wait(430)}
 if(t.isClosed())return {closed:true};
 check(same(t),'unexpected redirect');
 const ok=visible(t.getByText('OK',{exact:true}));
 const message=await ok.isVisible();
 const error=await t.locator('.popup.error:visible,.message.error:visible,.error-popup:visible').count()>0;
 if(message){await ok.click();await wait(270)}
 return {message,error};
}
async function input(key,value,section=page){
 const control=await field(key,section);
 const host=byName(t,locator(key,section).name+' host');
 if(await host.locator('a.dropdown').first().isVisible()){
  if((await host.innerText()).trim().split(/\r?\n/).at(-1).trim()!==value){
   await host.locator('a.dropdown').first().click();
   await t.getByText(value,{exact:true}).filter({visible:true}).last().click();
   await until(async()=>(await host.innerText()).trim().split(/\r?\n/).at(-1).trim()===value,'category selection failed');
  }
 }else{await control.fill(String(value));await control.blur()}
}
async function select(key,value,section=page){
 const area=grid(key,section);
 const row=visible(area.getByText(String(value),{exact:true}));
 await row.click();await wait(480);
}
async function tabTo(target){
 // Use the page's real tab sequence. Never synthesize a K2 rule or force tabindex.
 await target.waitFor({state:'visible'});
 for(let i=0;i<90;i++){
  if(await target.evaluate(el=>el===document.activeElement||el.contains(document.activeElement)))return;
  await t.keyboard.press('Tab');
 }
 throw new StepError('history filter was not reachable with Tab');
}
async function keyButton(key,section){
 await verify(t,user);
 await tabTo(await field(key,section));
 await t.keyboard.press('Enter');await wait(540);
}
async function historyKeyboard(value,section){
 await verify(t,user);
 if(ui[section].choice){
  const choice=locator('choice',section).name;
  const host=byName(t,choice+' host');
  await tabTo(host);
  await t.keyboard.press('Alt+ArrowDown');await wait(150);
  await t.keyboard.press('Home');
  for(let i=0;i<64;i++){
   if(await t.getByText(value,{exact:true}).filter({visible:true}).evaluateAll(
    nodes=>nodes.some(el=>el.closest('[aria-selected="true"],.selected,.highlighted,.active')||
      el===document.activeElement)))break;
   if((await host.innerText()).trim().split(/\r?\n/).at(-1).trim()===value)break;
   await t.keyboard.press('ArrowDown');await wait(65);
  }
  await t.keyboard.press('Enter');await wait(350);
  check((await host.innerText()).trim().split(/\r?\n/).at(-1).trim()===value,'keyboard did not select the requested status');
  if(ui[section].apply)await keyButton('apply',section);
 }else if(ui[section].preset){
  await keyButton('preset',section);
 }else{
  await keyboardCategory(t,value,{summary:locator('summary',section).name});
 }
 await wait(350);
}
async function attach(file,section){
 const control=await field('receipt',section);
 const id=(await control.getAttribute('id')).replace(/_FilePanel$/,'');
 const data=Buffer.from(file.content,'base64');
 await t.locator('[id='+JSON.stringify(id+'_file-inputId')+']').setInputFiles({
  name:file.name,mimeType:file.mime,buffer:data});
 await until(async()=>(await control.innerText()).includes(file.name)&&
     await control.evaluate(e=>e.classList.contains('uploaded')),'file upload failed',12000);
 await wait(200);
 return {name:file.name,bytes:data.length,sha256:crypto.createHash('sha256').update(data).digest('hex')};
}
function lineList(key,section){
 // Loaded on demand, so panel-based candidates never need the editable list helper.
 const {editableList}=require(path.join(scripts,'EditableList.cjs'));
 return editableList(t,locator(key,section).name,StepError);
}
async function rowAdd(q,section){
 await verify(t,user);
 const list=lineList(q.key,section);
 const data=Buffer.from(q.file.content,'base64');
 await list.add();
 for(const [caption,value] of Object.entries(q.values))await list.set(caption,value);
 let refused=null;
 if(q.blank){
  refused=!await list.accept();
  if(!refused)return {refused,file:{}};
 }
 await list.attach(q.receipt,{name:q.file.name,mimeType:q.file.mime,buffer:data});
 check(await list.accept(),'the list rejected a complete line');
 check(await list.row(q.match).count()===1,'the staged line is missing');
 return {refused,file:{name:q.file.name,bytes:data.length,sha256:crypto.createHash('sha256').update(data).digest('hex')}};
}
async function rowEdit(q,section){
 await verify(t,user);
 const list=lineList(q.key,section);
 await list.edit(q.match);
 for(const [caption,value] of Object.entries(q.values))await list.set(caption,value);
 check(await list.accept(),'the list rejected the changed line');
}
async function shot(filename){
 check(/^[a-z0-9-]{1,58}$/.test(filename)&&same(t),'invalid screenshot');
 const mask=t.locator('[name*="User"],[name*="Owner"],[name*="Origin"],[name*="Identity"],[name*="Reviewer"]');
 const destination=path.join(output,filename+'.png');
 check(!fs.existsSync(destination),'existing screenshot');
 await t.screenshot({path:destination,fullPage:true,mask:[mask],timeout:12000});
}
async function fits(section,keys){
 const ok=await t.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth+2&&window.innerWidth===390);
 const usable=[];
 for(const k of keys){
  const node=await field(k,section);
  if(!await node.isVisible()||!await node.isEnabled())continue;
  const b=await node.boundingBox();
  if(b&&b.width>8&&b.height>8&&b.x>=-1&&b.x+b.width<=392)usable.push(k);
 }
 return {fits:ok&&usable.length===keys.length,usable};
}

async function openTask(who,key,title,inbox){
 const url=urlFor(key);
 check((who==='owner'?['home','tasks','inbox']:['inbox']).includes(inbox)&&ui[inbox],'missing declared worklist page');
 await open(who,inbox);
 const form=spec.application.forms.find(f=>f.name===ui[inbox].form);
 const work=form.tabs?.filter(x=>x.worklist&&x.worklist.processFolder===trial.process.split('\\')[0])||[];
 check(work.length===1,'missing scoped worklist');
 if(work[0].name!==ui[inbox].tab)await tab(work[0].name);
 const rows=t.locator('.WorklistItemGridRow:visible');
 const process=trial.process.split('\\').at(-1);
 const owned=rows.filter({hasText:process});
 const matches=owned.filter({hasText:title});
 for(let retry=0;retry<5&&!await matches.count();retry++){
  await wait(720);
  if(await matches.count()||await owned.count())break;
  const refresh=visible(t.locator('.RefreshInput'));
  if(await refresh.isVisible())await refresh.click();
 }
 const target=(await matches.count())===1?matches:owned;
 check(await target.count()===1,'no unique matching work item');
 const count=await rows.count(),scoped=count===await owned.count();
 const popup=t.waitForEvent('popup',{timeout:16500}).catch(()=>null);
 await target.locator('.WorklistItemFirstCell span').first().click();
 const child=await popup;
 check(child,'no task popup');
 opened.add(child);
 await child.waitForURL(u=>u.origin===url.origin&&u.pathname===url.pathname,{timeout:18000,waitUntil:'domcontentloaded'});
 check(await child.opener()===t,'wrong opener');
 child.setDefaultTimeout(7000);
 await render(child);await verify(child,who);
 await close();
 t=child;page=key;await wait(570);await tab(ui[page].tab);
 const matched=async()=>has(await t.locator('body').innerText(),title)||await t.locator(
  '.runtime-form input:visible,.runtime-form textarea:visible').evaluateAll((items,text)=>items.some(x=>x.value.trim()===text),title);
 let claim=await matched();
 for(let i=0;i<8&&!claim;i++){await wait(320);claim=await matched()}
 return {scoped,count,who,key,claim};
}
function has(text,value){
 return text.normalize('NFKC').replace(/\s+/g,' ').toLowerCase().includes(String(value).toLowerCase());
}
async function execute(q){
 const s=q.section||page;
 if(q.op==='open')return open(q.who,q.page,q.deny,q.phone);
 if(q.op==='task')return openTask(q.who,q.page,q.title,q.inbox);
 if(q.op==='close')return close();
 check(t&&!t.isClosed()&&same(t)&&checked.has(user),'no verified page');
 if(q.op==='tab'){await tab(q.tab);return}
 if(q.op==='switch'){
  const url=urlFor(q.page);
  try {
   await t.waitForURL(u=>u.origin===url.origin&&u.pathname===url.pathname,
    {timeout:12000,waitUntil:'domcontentloaded'});
  } catch {
   const current=new URL(t.url());
   const active=Object.keys(ui).find(key=>ui[key]?.form&&
    current.origin===url.origin&&current.pathname===urlFor(key).pathname);
   throw new StepError('Expected Form '+q.page+' did not open after navigation'+
    (active ? '; still on '+active : '; no indexed Form was active'));
  }
  page=q.page;
  if(q.show)await tab(ui[page].tab);
  return;
 }
 if(q.op==='click')return click(q.key,s);
 if(q.op==='keyboard')return historyKeyboard(q.value,s);
 if(q.op==='keyButton')return keyButton(q.key,s);
 if(q.op==='select')return select(q.key,q.value,s);
 if(q.op==='fill'){for(const [key,value] of Object.entries(q.values))await input(key,value,s);return}
 if(q.op==='file')return attach(q.file,s);
 if(q.op==='rowAdd')return rowAdd(q,s);
 if(q.op==='rowEdit')return rowEdit(q,s);
 if(q.op==='rowRemove'){await verify(t,user);return lineList(q.key,s).remove(q.match)}
 if(q.op==='compare'){
  const result={};
  for(const [k,v] of Object.entries(q.values)){
   const ctrl=await field(k,s);
   await until(async()=>await ctrl.isVisible()&&await ctrl.evaluate((e,x)=>String(e.value??e.textContent).trim()===x,String(v)),
     'value not reloaded for '+k,4500);
   result[k]=true;
  }
  return result;
 }
 if(q.op==='visible')return (await field(q.key,s)).isVisible();
 if(q.op==='ready')return (await field(q.key,s)).waitFor();
 if(q.op==='fits')return fits(s,q.keys);
 if(q.op==='shot')return shot(q.name);
 if(q.op==='chart'){
  const source=locator('chart',s).name;
  const specView=spec.application.views.find(v=>v.name===source);
  const control=specView?.charts?.[0]?.name;
  check(control,'no chart locator');
  await clickCategory(t,q.value,{source,control});await wait(650);return;
 }
 if(q.op==='texts'){
  const area=q.key?grid(q.key,s):t.locator('body');
  const text=await area.innerText();
  return {seen:q.values.map(v=>has(text,v)),money:(q.money||[]).map(n=>
    [...text.replace(/,(?=\d\d\d(?:[.,]|\b))/g,'').matchAll(/(?:^|[^\d.-])(\d+(?:\.\d{1,2})?)(?![\d.])/g)]
     .some(m=>Math.round(Number(m[1])*100)===Math.round(Number(n)*100)))};
 }
 if(q.op==='row'){
  const area=grid(q.key,s);
  const rows=await area.locator('tr:visible').allInnerTexts();
  return q.values.map(([title,amount])=>rows.some(text=>has(text,title)&&
     [...text.replace(/,/g,'').matchAll(/(?:^|[^\d.-])(\d+(?:\.\d{1,2})?)(?![\d.])/g)]
       .some(m=>Math.round(Number(m[1])*100)===Math.round(Number(amount)*100))));
 }
 if(q.op==='guide'){
  const visible=[];
  const clean=x=>x.normalize('NFKC').replace(/\s+/g,' ').trim();
  for(const [key,label] of Object.entries(q.labels)){
   const target=byName(t,key);
   if(await target.isVisible()&&clean(await target.innerText()).includes(clean(label)))visible.push(key);
  }
  return {visible};
 }
 throw new StepError('unknown browser operation');
}
async function main(){
 check(code===path.basename(folder)&&/^[A-Z]{3,4}$/.test(code)&&trial.synthetic===true&&trial.code===code&&
   trial.kind==='smartbox-project'&&trial.runtime===spec.verification.runtimeBaseUrl&&root.protocol==='https:'&&
   !root.username&&!root.password&&!root.search&&!root.hash&&root.pathname==='/Runtime/'&&
   (!approved||new URL(approved.landing).origin===root.origin),'incorrect Runtime context');
 check(new Set(['owner','peer','engine'].map(x=>people[x].toLowerCase())).size===3,'expected three separate identities');
 const reader=readline.createInterface({input:process.stdin,crlfDelay:Infinity});
 for await(const line of reader){
  const request=JSON.parse(line);
  if(request.op==='quit')break;
  try{const answer=await execute(request);console.log(JSON.stringify({ok:true,answer:answer??null}))}
  catch(e){
   const where=(e.stack?.match(/runtime\.cjs:(\d+):\d+/)||[])[1];
   const issue=e instanceof StepError?e.message:e.name==='TimeoutError'?'Runtime timeout':'browser operation failed';
   console.log(JSON.stringify({ok:false,issue,where}));
  }
 }
}
main().catch(()=>{process.exitCode=1}).finally(async()=>{
 for(const p of [...opened].reverse())if(!p.isClosed())await p.close().catch(()=>{});
 for(const bridge of clients.values())await bridge.close().catch(()=>{});
});
