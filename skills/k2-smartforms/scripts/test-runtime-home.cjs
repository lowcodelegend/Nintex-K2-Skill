'use strict';
const {EventEmitter}=require('node:events'),assert=require('node:assert/strict');
const {observeHome}=require('./RuntimeHome.cjs');
const url=new URL('https://demo.example.test/Runtime/Form/ABCD.Home/');
function tab(){
 const p=new EventEmitter(),times=[];
 p.mainFrame=()=>p;p.url=()=>url.href;p.isClosed=()=>false;
 p.locator=()=>({first:()=>({waitFor:async({timeout})=>{
  times.push(timeout);
  if(times.length===1)throw Object.assign(Error('slow'),{name:'TimeoutError'});
 }})});
 const send=(href=url.href,status=200,method='GET')=>p.emit('response',{
    request:()=>({resourceType:()=>'document',method:()=>method}),frame:()=>p,url:()=>href,status:()=>status});
 return {p,times,send};
}
(async()=>{
 const {p,times,send}=tab(),probe=observeHome(p,url);
 send();send();
 assert.equal(await probe.wait(),'extended');
 assert.deepEqual(times,[20000,25000]);
 probe.stop();assert.equal(p.listenerCount('response'),0);
 for(const tail of ['ABCD.Task/','ABCD.Home/?x=1','ABCD.Home/#a','ABCD.Home','ABCD.Task/?SN=5']){
   assert.throws(()=>observeHome(p,new URL('../'+tail,url)));
 }
 for(const problem of ['single','redirect','error','method','away']){
  const t=tab(),h=observeHome(t.p,url);
  t.send();
  if(problem==='redirect')t.send('https://auth.example.test/login');
  if(problem==='error')t.send(url.href,503);
  if(problem==='method')t.send(url.href,200,'POST');
  if(problem==='away')t.p.url=()=>'https://auth.example.test/';
  if(problem!=='single')t.send();
  await assert.rejects(()=>h.wait(),/slow/);
  assert.deepEqual(t.times,[20000]);h.stop();
 }
 console.log('PASS bounded Home warm-up without sign-in, HTTP retry, POST or task navigation.');
})().catch(e=>{console.error(e.message);process.exitCode=1});
