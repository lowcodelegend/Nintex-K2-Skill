'use strict';
// Only a boolean autofill signal crosses the page boundary. No Network domain or tracing.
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
// Runs synchronously on the selected page so navigation cannot race the checks and click.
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
  button.click();
  return 'sent';
}
  const constants={runtime,landing,realm,auth,post,callback,clientId};
  const setup=Object.entries(constants).map(([k,v])=>'const '+k+'='+JSON.stringify(v)+';').join('');
  const expression=(sent,manual)=>'(()=>{'+setup+exact.toString()+login.toString()+step.toString()+'return step('+Boolean(sent)+','+Boolean(manual)+')})()';
  return {landing,login,expression};
}
async function main() {
  const file=path.join(process.env.LOCALAPPDATA,'K2Skills','Keycloak.json');
  const {landing,login,expression}=bind(JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,'')));

  const [port,mode,manual]=process.argv.slice(2);
  if(!['9346','9347'].includes(port) || !['reuse','fresh'].includes(mode) || !['auto','manual'].includes(manual)) throw Error();
  const base='http://127.0.0.1:'+port;
  const wait=ms=>new Promise(r=>setTimeout(r,ms));
  async function api(path, method='GET'){
    const res=await fetch(base+path,{method,redirect:'error',signal:AbortSignal.timeout(2500)});
    if(!res.ok) throw Error();
    return res.json();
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
    let id=0,sent=false;
    for(let i=0;i<60;i++){
      const result=await new Promise((resolve,reject)=>{
        const timer=setTimeout(()=>reject(Error()),2500);
        ws.onmessage=e=>{
          const m=JSON.parse(e.data);
          if(m.id!==id) return;
          clearTimeout(timer);
          resolve(m.result?.result?.value);
        };
        ws.send(JSON.stringify({id:++id,method:'Runtime.evaluate',params:{expression:expression(sent,manual==='manual'),returnByValue:true,userGesture:false}}));
      });
      // On ambiguous navigation, never retry a potential submission.
      if(result==='sent') sent=true;
      else if(result==='ready') return sent?'submitted-ready':'ready';
      else if(['attend','rejected','mfa'].includes(result)) return result;
      else if(result!=='waiting') return 'attend';
      await wait(250);
    }
    return 'attend';
  } finally {ws.close()}
}
module.exports={bind};
if(require.main===module){
 const stop=setTimeout(()=>{console.log('attend');process.exit(0)},24000);
 main().then(s=>console.log(s),()=>console.log('attend')).finally(()=>clearTimeout(stop));
}
