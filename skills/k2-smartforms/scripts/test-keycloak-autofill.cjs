'use strict';
// Test the same expression sent to Edge, without a live browser or any credentials.
const {bind,observe,release}=require('./K2EdgeAutofill.cjs');
const vm=require('node:vm');
const assert=require('node:assert/strict');
const realm='https://id.example.test/realms/Test/';
const callback='https://k2.example.test/Runtime/account/signin-oidc';
const config={landing:'https://k2.example.test/Runtime/Form/APP.Home/',clientId:'demo',realm,callback};
const {expression,login}=bind(config);
const auth=realm+'protocol/openid-connect/auth?client_id=demo&redirect_uri='+encodeURIComponent(callback);
const post=realm+'login-actions/authenticate?client_id=demo';
const location={href:auth};
const window={};
let focused=true, obscured=false, error=false, mfa=false;
const form={method:'post',action:post,querySelector:s=>s.includes('username')?user:s.includes('password')?password:button};
const elem={form,getClientRects:()=>[1],matches:q=>q===':autofill',hasAttribute:()=>false};
const user={...elem},password={...elem},button={...elem,getBoundingClientRect(){return {left:10,top:30,width:100,height:20}}};
for(const input of [user,password])Object.defineProperty(input,'value',{get(){throw Error('Unexpected credential access')}});
const document={readyState:'complete',visibilityState:'visible',hasFocus:()=>focused,elementFromPoint:()=>obscured?null:button,
 querySelector:q=>q.startsWith('form#')?form:q.includes('#input-error')?error:q.includes('#otp')?mfa:q.includes('.form .view'),
 querySelectorAll:q=>q.startsWith('form#')?[form]:[password]};
const step=(sent=false,manual=false)=>vm.runInNewContext(expression(sent,manual),{URL,window,top:window,location,document});
const eligible=step();
assert.equal(eligible.x,60);assert.equal(eligible.y,40);
focused=false;assert.equal(step(),'waiting');focused=true;
obscured=true;assert.equal(step(),'attend');obscured=false;
assert.equal(step(true),'waiting');
assert.equal(step(false,true),'attend');
for(const s of [auth+'&client_id=demo',auth.replace('Test','Wrong'),auth.replace('id.','id.evil.'),auth.replace('signin-oidc','other')])assert(!login(new URL(s)));
for(const action of ['https://other.test/login',post.replace('demo','bad')]){
 form.action=action;
 assert.equal(step(),'attend');
}
form.action=post;
password.matches=()=>false;
assert.equal(step(),'waiting');
location.href=post;
error=true;
assert.equal(step(true),'rejected');
error=false;mfa=true;
assert.equal(step(true),'mfa');
mfa=false;location.href=config.landing;
assert.equal(step(true),'ready');

assert.throws(()=>bind({...config,realm:'http://id.example.test/realms/Test/'}));
assert.throws(()=>bind({...config,callback:'https://other.test/Runtime/account/signin-oidc'}));
async function test(states,manual=false,fail=false){
 const events=[];
 const call=async(method,p)=>{
   if(method==='Runtime.evaluate'){const next=states.shift();if(next==='gone')throw Error('context destroyed');return {result:{value:next}}}
   assert.equal(method,'Input.dispatchMouseEvent');assert.equal(p.x,60);assert.equal(p.y,40);
   events.push(p.type);if(fail)throw Error('uncertain');
 };
 const result=await observe(call,expression,manual,async()=>{}).catch(()=> 'attend');
 return [result,events.join(',')];
}
(async()=>{
 const pair='mousePressed,mouseReleased';
 assert.deepEqual(await test([eligible,eligible,'waiting','ready']),['submitted-ready',pair]);
 assert.deepEqual(await test([eligible,eligible,'rejected',eligible]),['rejected',pair]);
 assert.deepEqual(await test([eligible,eligible,eligible]),['attend',pair]);
 assert.deepEqual(await test([eligible,{x:61,y:40}]),['attend','']);
 assert.deepEqual(await test([eligible,eligible],true),['attend','']);
 assert.deepEqual(await test([eligible,'mfa']),['mfa','']);
 assert.deepEqual(await test([eligible,eligible],false,true),['attend','mousePressed']);
 assert.deepEqual(await test(['ready']),['ready','']);
 assert.deepEqual(await test(['gone','waiting',eligible,'gone',eligible,eligible,'gone','ready']),['submitted-ready',pair]);
 assert.deepEqual(await test(Array(9).fill('gone')),['attend','']);
 for(const [mode,state,others,closed] of [['reuse','ready',1,true],['reuse','submitted-ready',1,true],['reuse','ready',0,false],['reuse','mfa',1,false],['reuse','attend',1,false],['fresh','ready',1,false]]){
  const calls=[],api=async p=>{calls.push(p);return p==='/json/list'?[{type:'page',id:'a'},...(others?[{type:'page',id:'b'}]:[])]:''};
  assert.equal(await release(api,mode,{id:'a'},state),closed);
  assert.equal(calls.includes('/json/close/a'),closed);
 }
 console.log('PASS one pinned Edge submission, manual mode, focus, origin, rejection, MFA, changed target, uncertainty and Runtime');
})().catch(e=>{console.error(e.message);process.exitCode=1});
