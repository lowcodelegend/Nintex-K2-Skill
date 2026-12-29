'use strict';
// Drive any authored K2 application in the dedicated, already signed-in Edge windows.
// Never reads cookies, tokens or login fields. Never signs in. Never repeats an action.
const fs=require('node:fs'),path=require('node:path');
const {editableList}=require('./EditableList.cjs');
const wait=ms=>new Promise(r=>setTimeout(r,ms));
class StepError extends Error {}
const check=(test,reason)=>{if(!test)throw new StepError(reason)};
async function until(fn,reason,ms=8000){
  const end=Date.now()+ms;
  while(Date.now()<end){if(await fn())return;await wait(150)}
  throw new StepError(reason);
}
const json=file=>JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,''));
const named=name=>'[name='+JSON.stringify(name)+']';
// Runs in the page. A loading cover can be a real element or a ::before layer that ignores clicks.
function coverOnPage(){
  const wide=innerWidth*0.8,tall=innerHeight*0.8;
  for(const host of [document.documentElement,document.body])for(const layer of ['::before','::after']){
    const s=getComputedStyle(host,layer);
    if(s.content==='none'||s.content==='normal'||s.display==='none'||s.visibility==='hidden'||Number(s.opacity)<0.05)continue;
    if(['fixed','absolute'].includes(s.position)&&parseFloat(s.width)>=wide&&parseFloat(s.height)>=tall&&!(Number(s.zIndex)<0))return 'page layer';
  }
  for(const e of document.elementsFromPoint(innerWidth/2,innerHeight/2)){
    if(e.closest('.runtime-form,.form,.popup'))return '';
    const s=getComputedStyle(e),b=e.getBoundingClientRect();
    if(e!==document.body&&e!==document.documentElement&&['fixed','absolute'].includes(s.position)&&
      Number(s.opacity)>0.05&&b.width>=wide&&b.height>=tall)return 'element layer';
  }
  return '';
}
function page(t,options={}){
  const seen=l=>l.filter({visible:true}).first();
  const field=name=>seen(t.locator(named(name)));
  const text=value=>seen(t.getByText(value,{exact:true}));
  const uncovered=()=>until(async()=>!await t.evaluate(coverOnPage),'A loading cover still hides the page.',options.coverMs||6000);
  const tab=async caption=>{
    const tabs=t.locator('.tab-text:visible');
    await tabs.first().waitFor();
    const all=(await tabs.allTextContents()).map(x=>x.trim());
    check(all.filter(x=>x===caption).length===1,'Expected one tab named '+caption);
    await tabs.nth(all.indexOf(caption)).click();await wait(400);
  };
  // Fill through the keyboard path so K2 keeps the value, then leave the control.
  const fill=async(name,value)=>{
    const host=seen(t.locator(named(name+' host'))),drop=host.locator('a.dropdown');
    if(await drop.first().isVisible()){
      // K2 closes an open menu when the page scrolls, so scroll first.
      await drop.first().scrollIntoViewIfNeeded();await wait(300);
      await drop.first().click();
      await seen(t.getByText(String(value),{exact:true})).waitFor();
      await t.getByText(String(value),{exact:true}).filter({visible:true}).last().click();
    }else{
      const own=field(name);await own.waitFor();
      const inner=own.locator('input:visible,textarea:visible').first();
      const target=await own.evaluate(e=>/^(INPUT|TEXTAREA)$/.test(e.tagName))?own:inner;
      await target.fill(String(value));await target.press('Tab');
    }
    await wait(250);
  };
  const value=async name=>{
    const f=field(name);
    return String(await f.evaluate(e=>e.value??e.querySelector('input,textarea')?.value??e.innerText)).trim();
  };
  // Returns the message K2 showed, or ''. The caller decides whether a message is expected.
  const message=async()=>{
    const ok=text('OK');
    if(!await ok.isVisible())return '';
    const box=seen(t.locator('.popup:visible,[role=dialog]:visible,[role=alertdialog]:visible'));
    const said=await box.isVisible()?(await box.innerText()).replace(/\s+/g,' ').trim():'message';
    await ok.click();await wait(300);
    return said||'message';
  };
  const click=async name=>{
    await uncovered();
    const f=field(name);await f.waitFor();await f.click();await wait(700);
    if(t.isClosed())return '';
    const yes=seen(t.getByText(/^(Yes|Confirm)$/));
    if(await yes.isVisible()){await yes.click();await wait(500)}
    return t.isClosed()?'':message();
  };
  const attach=async(name,file)=>{
    const f=field(name),id=(await f.getAttribute('id')).replace(/_FilePanel$/,'');
    await t.locator('[id='+JSON.stringify(id+'_file-inputId')+']').setInputFiles(file);
    await until(async()=>(await f.innerText()).includes(file.name),'The file was not accepted.',12000);
  };
  const enabled=async name=>{
    const f=field(name);
    return await f.isVisible()&&await f.evaluate(e=>!e.disabled&&!/\bdisabled\b/.test(e.className)&&e.getAttribute('aria-disabled')!=='true');
  };
  const select=async(view,value)=>{
    const grid=t.locator('.grid'+named(view)+':visible').first();
    const hits=grid.getByText(String(value),{exact:true}).filter({visible:true}),next=grid.locator('a.paging-right:not(.disabled):visible');
    await hits.first().waitFor({timeout:3000}).catch(()=>{});
    // Long lists have pages.
    for(let i=0;i<20&&!await hits.count()&&await next.count();i++){await next.first().click();await wait(900)}
    check(await hits.count(),'No list row shows '+value);
    // A number can also be a count in another row. Prefer the row that starts with it.
    const at=await hits.evaluateAll((all,v)=>Math.max(0,all.findIndex(e=>
      [...(e.closest('tr')?.cells||[])].map(c=>c.innerText.trim()).find(Boolean)===v)),String(value));
    await hits.nth(at).click();await wait(800);
  };
  // Some designs hide the tab strip and use a sidebar instead.
  const hasTabs=async()=>await t.locator('.tab-text:visible').count()>0;
  return {t,tab,hasTabs,fill,value,click,attach,enabled,select,message,uncovered,
    list:view=>editableList(t,view,StepError),
    visible:name=>field(name).isVisible(),
    // Page text plus the values of visible inputs. A cover fails here rather than passing on hidden text.
    read:async()=>{
      await uncovered();
      return (await t.locator('body').innerText())+'\n'+(await t.locator('input:visible,textarea:visible')
        .evaluateAll(a=>a.filter(e=>e.type!=='password').map(e=>e.value))).join('\n');
    },
    shot:async file=>{await uncovered();check(!fs.existsSync(file),'Use a new screenshot name.');
      await t.screenshot({path:file,fullPage:true,animations:'disabled'})},
    close:()=>t.isClosed()?null:t.close()};
}
// runtime: the approved https Runtime URL. people: {owner:'LABEL:name',peer:'LABEL:name'}
// localhost: this machine is the K2 server. A task link to localhost then opens at the signed-in Runtime address.
async function connect({runtime,code,people,localhost}){
  const {chromium}=require('playwright-core');
  const root=new URL(runtime.replace(/\/+$/,'')+'/');
  check(root.protocol==='https:'&&!root.username&&!root.search&&!root.hash&&/\/Runtime\/$/i.test(root.pathname),'Use the approved HTTPS Runtime URL.');
  check(/^[A-Z]{3,4}$/.test(code),'Supply the application code.');
  const cache=path.join(process.env.LOCALAPPDATA,'K2Skills'),users=new Map(),opened=[];
  const inside=t=>t.url().startsWith(root.href);
  const settle=async(t,who)=>{
    check(inside(t),'Sign in to the dedicated Edge window first.');
    t.setDefaultTimeout(8000);
    await t.locator('.runtime-form .view:visible,.runtime-form .ControlPack-Worklist:visible').first().waitFor({timeout:25000});
    await t.waitForFunction(()=>Boolean(window.SourceCode?.Forms?.Settings?.User?.FQN),null,{timeout:12000});
    check(await t.evaluate(x=>window.SourceCode.Forms.Settings.User.FQN.toLowerCase()===x.toLowerCase(),people[who]),
      'The Edge window is signed in as someone else.');
    await wait(500);
    const p=page(t);await p.uncovered();return p;
  };
  const as=async who=>{
    check(['owner','peer'].includes(who)&&/^[^:\s]+:.+/.test(people[who]||''),'Expected a qualified account for '+who);
    if(users.has(who))return users.get(who).api;
    const label=who==='owner'?'attended-dev':'attended-peer',s=json(path.join(cache,'Sessions',label+'.json'));
    check(s.runtimeOrigin===root.origin&&s.port===(who==='owner'?9346:9347)&&
      s.profilePath.toLowerCase()===path.join(cache,'BrowserProfiles',label).toLowerCase(),'That Edge window belongs to another environment.');
    const bridge=await chromium.connectOverCDP('http://127.0.0.1:'+s.port,{timeout:6500});
    if(localhost)await bridge.contexts()[0].route(u=>u.origin==='https://localhost'&&/^\/Runtime\//i.test(u.pathname),r=>{
      const u=new URL(r.request().url());
      return r.request().isNavigationRequest()?r.fulfill({status:302,headers:{location:root.origin+u.pathname+u.search}}):r.continue();
    });
    const open=async(form,params={},size)=>{
      check(form.startsWith(code+'.'),'Outside this application: '+form);
      const url=new URL('Form/'+encodeURIComponent(form)+'/',root);url.search=new URLSearchParams(params);
      const t=await bridge.contexts()[0].newPage();opened.push(t);
      if(size)await t.setViewportSize(size);
      await t.goto(url.href,{waitUntil:'domcontentloaded',timeout:45000});
      return settle(t,who);
    };
    // Find one task by workflow name and row text, then open it the way a person does.
    const task=async(p,{process,text,instance,form,wait:patience=30000})=>{
      check(opened.includes(p.t),'Open the worklist page with this helper.');
      const rows=p.t.locator('.WorklistItemGridRow:visible').filter({hasText:process});
      // A short folio such as 36 also occurs in a time or a longer number. Prefer a whole cell.
      const whole=text?rows.filter({has:p.t.getByText(String(text),{exact:true})}):rows,part=text?rows.filter({hasText:String(text)}):rows;
      // The workflow instance number is exact, also when all tasks share one title.
      let mine=instance?p.t.locator('.WorklistItemGridRow[data-serial^="'+Number(instance)+'_"]:visible'):whole;const end=Date.now()+patience;
      while(!await mine.count()&&Date.now()<end){
        const refresh=p.t.locator('.RefreshInput:visible').first();
        if(await refresh.isVisible())await refresh.click();
        await wait(1500);
      }
      if(!instance&&!await mine.count()&&!/^\d+$/.test(text||''))mine=part;
      const count=await mine.count();
      if(!count)return null;
      check(count===1,'Expected one matching task, found '+count);
      // A Worklist can open the task in a new window or in this one.
      const from=p.t.url(),popup=Promise.race([p.t.waitForEvent('popup',{timeout:16500}).catch(()=>null),
        p.t.waitForURL(u=>u.href!==from&&u.href.startsWith(root.href+'Form/'),{timeout:16500,waitUntil:'commit'}).then(()=>p.t,()=>null)]);
      // The link needs a real mouse click on its text. A click on the row only selects it.
      await mine.locator('.WorklistItemFirstCell span').first().click();
      const t=await popup;
      check(t,'The task did not open.');
      if(t!==p.t)opened.push(t);
      await t.waitForURL(u=>u.href.startsWith(root.href+'Form/')&&decodeURIComponent(u.pathname.slice(root.pathname.length+5)).startsWith(form||code+'.'),
        {timeout:20000,waitUntil:'domcontentloaded'}).catch(()=>{throw new StepError('The task opened a different page.')});
      return settle(t,who);
    };
    const api={open,task};users.set(who,{bridge,api});return api;
  };
  const close=async()=>{
    for(const t of opened.reverse())if(!t.isClosed())await t.close().catch(()=>{});
    for(const u of users.values())await u.bridge.close().catch(()=>{});
  };
  return {as,close};
}
module.exports={connect,page,coverOnPage,StepError,until,check};
