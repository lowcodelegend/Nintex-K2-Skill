'use strict';
// Test the same expression sent to Edge, without a live browser or any credentials.
const {bind}=require('./K2EdgeAutofill.cjs');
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
let clicks=0, error=false, mfa=false;
const form={method:'post',action:post,querySelector:s=>s.includes('username')?user:s.includes('password')?password:button};
const elem={form,getClientRects:()=>[1],matches:q=>q===':autofill',hasAttribute:()=>false};
const user={...elem},password={...elem},button={...elem,click(){clicks++}};
const document={readyState:'complete',
 querySelector:q=>q.startsWith('form#')?form:q.includes('#input-error')?error:q.includes('#otp')?mfa:q.includes('.form .view'),
 querySelectorAll:q=>q.startsWith('form#')?[form]:[password]};
const step=(sent=false,manual=false)=>vm.runInNewContext(expression(sent,manual),{URL,window,top:window,location,document});
assert.equal(step(),'sent');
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
assert.equal(clicks,1);
assert.throws(()=>bind({...config,realm:'http://id.example.test/realms/Test/'}));
assert.throws(()=>bind({...config,callback:'https://other.test/Runtime/account/signin-oidc'}));
console.log('PASS one autofill submission, manual mode, trusted URL checks, rejection, MFA and Runtime recognition');
