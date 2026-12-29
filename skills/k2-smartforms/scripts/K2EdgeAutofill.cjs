'use strict';
// Read only page state, autofill presence and the pinned submit button location. No network capture, credentials or storage.
const fs=require('node:fs');
const path=require('node:path');
function bind(config) {
  const {landing,realm,clientId,callback}=config;
  if (![landing,realm,clientId,callback].every(v=>typeof v==='string' && v.length)) throw Error();
  const runtime=new URL(landing).origin;
  for(const value of [landing,realm,callback]){
    const url=new URL(value);
    if(url.protocol!=='https:' || url.username || url.password || url.search || url.hash || url.href!==value) throw Error();
  }
  if(!/^\/Runtime\/(Form|View)\/[^/]+\/?$/.test(new URL(landing).pathname) ||
     !/^\/(?:auth\/)?realms\/[a-zA-Z0-9._-]+\/$/.test(new URL(realm).pathname) ||
     callback!==runtime+'/Runtime/account/signin-oidc' || !/^[a-zA-Z0-9._-]+$/.test(clientId)) throw Error();
  const auth=realm+'protocol/openid-connect/auth';
  const post=realm+'login-actions/authenticate';
function exact(url, target) {
  return !url.username && !url.password && !url.hash && url.origin+url.pathname===target;
}
function login(url) {
  const single=(key,value)=>url.searchParams.getAll(key).length===1 && url.searchParams.get(key)===value;
  return exact(url,auth) && single('client_id',clientId) && single('redirect_uri',callback);
}
// Validate the top-level document and the entire submit target on every observation.
function step(sent,manual) {
  const url=new URL(location.href);
  if(exact(url,landing) && !url.search && document.readyState==='complete' && !document.querySelector('input[type=password],input[autocomplete=one-time-code]') &&
      document.querySelector('.form .view, .form .view-canvas, .form .runtime-form, .runtime-form .view'))
    return 'ready';
  if(url.origin===new URL(realm).origin && document.readyState==='complete') {
    if(document.querySelector('#input-error,.alert-error,[aria-invalid=true]')) return 'rejected';
    if(document.querySelector('#otp,input[autocomplete=one-time-code]')) return 'mfa';
  }
  if(!login(url)) {
    if(url.origin===new URL(realm).origin) return 'attend';
    return 'waiting';
  }
  if(document.readyState!=='complete' || sent) return 'waiting';
  if(manual || window!==top || document.querySelector('[role="alert"], #input-error, .alert-error')) return 'attend';
  const form=document.querySelector('form#kc-form-login');
  if(!form || document.querySelectorAll('form#kc-form-login').length!==1 || form.method!=='post' || !exact(new URL(form.action),post) ||
     (form.target && form.target!=='_self') || document.querySelectorAll('input[type=password]').length!==1)
    return 'attend';
  const user=form.querySelector('input#username[name=username][autocomplete=username]');
  const password=form.querySelector('input#password[name=password][type=password][autocomplete=current-password]');
  const button=form.querySelector('input#kc-login[name=login][type=submit]');
  const clients=new URL(form.action).searchParams.getAll('client_id');
  if(clients.length && (clients.length!==1 || clients[0]!==clientId)) return 'attend';
  if(![user,password,button].every(el=>el && el.form===form && !el.disabled && el.getClientRects().length) ||
     ['formaction','formmethod','formtarget'].some(a=>button.hasAttribute(a))) return 'attend';
  if(!user.matches(':autofill') || !password.matches(':autofill')) return 'waiting';
  if(document.visibilityState!=='visible'||!document.hasFocus())return 'waiting';
  const rect=button.getBoundingClientRect();
  const x=rect.left+rect.width/2,y=rect.top+rect.height/2;
  if(!Number.isFinite(x)||!Number.isFinite(y)||x<0||y<0||document.elementFromPoint(x,y)!==button)return 'attend';
  return {x,y};
}
  const constants={runtime,landing,realm,auth,post,callback,clientId};
  const setup=Object.entries(constants).map(([k,v])=>'const '+k+'='+JSON.stringify(v)+';').join('');
  const expression=(sent,manual)=>'(()=>{'+setup+exact.toString()+login.toString()+step.toString()+'return step('+Boolean(sent)+','+Boolean(manual)+')})()';
  return {landing,login,expression};
}
// A synchronous element.click() ran before Edge committed autofill on this provider.
// Use one ordinary browser click after two matching observations. Never resubmit an
// ambiguous attempt. The only eligible tab was created for this invocation.
async function observe(call,expression,manual,wait){
  let sent=false,lost=0;
  const inspect=async()=> {
    // The page context disappears while a page changes. That is a reason to look again, not a failure.
    // Too many in a row means the tab itself is gone.
    try{
      const reply=await call('Runtime.evaluate',{expression:expression(sent,manual),returnByValue:true,userGesture:false});
      lost=0;
      return reply?.result?.value;
    }catch(e){
      if(++lost>8)throw e;
      return 'waiting';
    }
  };
  for(let i=0;i<150;i++){
    const state=await inspect();
    if(state==='ready')return sent?'submitted-ready':'ready';
    if(['attend','mfa','rejected'].includes(state))return state;
    if(state && typeof state==='object' && !sent && !manual &&
       Number.isFinite(state.x)&&Number.isFinite(state.y)&&state.x>0&&state.y>0){
      await wait(850);
      const current=await inspect();
      if(current==='waiting')continue;
      if(!current || current.x!==state.x || current.y!==state.y)return ['rejected','mfa'].includes(current)?current:'attend';
      const args={x:state.x,y:state.y,button:'left',clickCount:1};
      sent=true;
      await call('Input.dispatchMouseEvent',{type:'mousePressed',...args,buttons:1});
      await call('Input.dispatchMouseEvent',{type:'mouseReleased',...args,buttons:0});
    }else if(state!=='waiting')return 'attend';
    await wait(250);
  }
  return 'attend';
}
// A tab opened only to check the sign-in has done its job. Keep it when a person has to act, or when it is the last one.
async function release(api,mode,page,state){
  if(mode!=='reuse'||!['ready','submitted-ready'].includes(state))return false;
  const others=(await api('/json/list')).filter(p=>p.type==='page'&&p.id!==page.id);
  if(!others.length)return false;
  await api('/json/close/'+page.id,'GET',false);
  return true;
}
async function main() {
  const file=path.join(process.env.LOCALAPPDATA,'K2Skills','Keycloak.json');
  const {landing,login,expression}=bind(JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,'')));

  const [port,mode,manual]=process.argv.slice(2);
  if(!['9346','9347'].includes(port) || !['reuse','fresh'].includes(mode) || !['auto','manual'].includes(manual)) throw Error();
  const base='http://127.0.0.1:'+port;
  const wait=ms=>new Promise(r=>setTimeout(r,ms));
  async function api(path, method='GET', body=true){
    const res=await fetch(base+path,{method,redirect:'error',signal:AbortSignal.timeout(2500)});
    if(!res.ok) throw Error();
    return body?res.json():res.text();
  }
  let page;
  if(mode==='reuse') {
    // Own a new tab. Never submit an arbitrary pre-existing sign-in page.
    page=await api('/json/new?'+encodeURIComponent(landing),'PUT');
  } else {
    for(let i=0;i<30 && !page;i++){
      const pages=(await api('/json/list')).filter(p=>p.type==='page' &&
         (p.url===landing || login(new URL(p.url))));
      if(pages.length>1) break;
      page=pages[0];
      if(!page) await wait(200);
    }
  }
  if(!page || !/^[a-f0-9]+$/i.test(page.id)) return 'attend';
  const ws=new WebSocket('ws://127.0.0.1:'+port+'/devtools/page/'+page.id);
  try {
    await new Promise((resolve,reject)=>{ws.onopen=resolve;ws.onerror=reject});
    let id=0;
    const call=(method,params)=>new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>reject(Error()),2500);
      ws.onmessage=e=>{
        const m=JSON.parse(e.data);
        if(m.id!==id)return;
        clearTimeout(timer);
        if(m.error||m.result?.exceptionDetails)reject(Error());
        else resolve(m.result);
      };
      ws.send(JSON.stringify({id:++id,method,params}));
    });
    await call('Page.bringToFront',{});
    const state=await observe(call,expression,manual==='manual',wait);
    // The sign-in result stands even if the tab cannot be closed.
    await release(api,mode,page,state).catch(()=>{});
    return state;
  } finally {ws.close()}
}
module.exports={bind,observe,release};
if(require.main===module){
 const stop=setTimeout(()=>{console.log('attend');process.exit(0)},50000);
 main().then(s=>console.log(s),()=>console.log('attend')).finally(()=>clearTimeout(stop));
}
