'use strict';
// Isolated unit test. No network, browser, profile or PowerShell process.
const assert=require('node:assert/strict'),path=require('node:path'),fs=require('node:fs'),vm=require('node:vm');
const config={landing:'https://runtime.example.test/Runtime/Form/ABC.Home/',
 realm:'https://auth.example.test/realms/Demo/',clientId:'local',
 callback:'https://runtime.example.test/Runtime/account/signin-oidc'};
const moduleCopy={exports:{}}, files=[], calls=[];
const shell='C:\\Program Files\\PowerShell\\7\\pwsh.exe';
const mock={argv:['node','entry.cjs'],env:{LOCALAPPDATA:'C:\\Profiles',ProgramFiles:'C:\\Program Files'}};
let succeeds=true;
function dependency(name){
 if(name==='node:path')return path.win32;
 if(name==='node:fs')return {readFileSync(file){files.push(file);return JSON.stringify(config)}};
 if(name==='node:child_process')return {execFile(exe,args,options,callback){
   calls.push({exe,args});
   if(succeeds)callback(null,{stdout:'PASS '+args[args.indexOf('-Which')+1]+' fresh Runtime identity.\r\n'});
   else callback(Error('no retry'));
 }};
 if(name==='node:util'||name==='./K2EdgeAutofill.cjs')return require(name);
 throw Error('Unexpected module '+name);
}
vm.runInNewContext(fs.readFileSync(path.join(__dirname,'RuntimeRenewal.cjs'),'utf8'),{
 URL,module:moduleCopy,__dirname:'C:\\Test\\scripts',process:mock,require:dependency
});
const {isRead,trustedShell,renewReads}=moduleCopy.exports;
const root=new URL('https://runtime.example.test/Runtime/');
const home=new URL(config.landing), events=[];
const login=config.realm+'protocol/openid-connect/auth?client_id=local&redirect_uri='+encodeURIComponent(config.callback);
const page=(location=login,warning=false)=>({url:()=>location,isClosed:()=>false,locator:()=>({count:async()=>Number(warning)})});
const begin=()=>renewReads({dir:'C:\\Project',accounts:'C:\\identity.json',code:'ABC',root,
 session:key=>['owner','peer'].includes(key),report:key=>events.push(key)});
(async()=>{
 for(const bad of ['ABC.Task/','ABC.Home/?id=5','ABC.Home/#a','ABC.Item%20editor/','ABD.Home/']){
   assert.equal(isRead(new URL('Form/'+bad,root),root,'ABC'),false);
 }
 assert(!isRead(new URL('https://other.example.test/Runtime/Form/ABC.Home/'),root,'ABC'));
 assert(trustedShell(shell,mock.env.ProgramFiles));
 assert(trustedShell('C:\\Program Files\\WindowsApps\\Microsoft.PowerShell_7.7.1.0_x64__8wekyb3d8bbwe\\pwsh.exe',mock.env.ProgramFiles));
 assert(!trustedShell('C:\\user\\pwsh.exe',mock.env.ProgramFiles));
 const renew=begin();
 assert(!await renew(page(),home,'owner'));
 assert.equal(files.length,0);
 mock.argv.push('--saved-read',shell);
 assert(!await renew(page(login,true),home,'owner'));
 assert(!await renew(page(login.replace('local','other')),home,'owner'));
 assert.equal(calls.length,0);
 assert(await renew(page(),home,'owner'));
 assert(!await renew(page(),home,'owner'));
 assert.equal(calls.length,1);
 assert.equal(calls[0].exe,shell);
 assert.equal(calls[0].args.at(-1),'-UseSavedSignIn');
 succeeds=false;
 assert(!await renew(page(),home,'peer'));
 assert(!await renew(page(),home,'peer'));
 assert.equal(calls.length,2);
 assert.deepEqual(events,['owner']);
 assert(files.every(p=>p==='C:\\Profiles\\K2Skills\\Keycloak.json'));
 console.log('PASS opt-in, read-only routes, alerts, account checks and one renewal per user.');
})().catch(e=>{console.error(e.message);process.exitCode=1});
