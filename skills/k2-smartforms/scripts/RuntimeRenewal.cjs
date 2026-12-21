'use strict';
const path=require('node:path'),fs=require('node:fs');
const {promisify}=require('node:util');
const exec=promisify(require('node:child_process').execFile);
const {bind}=require('./K2EdgeAutofill.cjs');

// Only a fresh, known read can be revisited. A popup may allocate a task and is never replayed.
function isRead(url,root,code){
 if(!/^[A-Z]{3,4}$/.test(code)||root.protocol!=='https:'||url.origin!==root.origin||
   url.username||url.password||url.search||url.hash)return false;
 return ['Home','Desk','Schedule','Setup','Corrections','Filters','Details'].some(name=>
    url.href===new URL('Form/'+code+'.'+name+'/',root).href);
}
function trustedShell(shell,base){
 if(typeof shell!=='string'||!base||!path.isAbsolute(shell))return false;
 const relative=path.relative(base,shell).replaceAll('\\','/');
 return /^(PowerShell\/7|WindowsApps\/Microsoft\.PowerShell_7\.[0-9.]+_x64__8wekyb3d8bbwe)\/pwsh\.exe$/i.test(relative);
}
function renewReads({dir,accounts,code,root,session,report}){
 const attempted=new Set();
 return async(t,url,key)=>{
   if(process.argv.at(-2)!=='--saved-read'||attempted.has(key)||!isRead(url,root,code))return false;
   const shell=process.argv.at(-1);
   if(!trustedShell(shell,process.env.ProgramFiles)||!['owner','peer'].includes(key))return false;
   const config=path.join(process.env.LOCALAPPDATA,'K2Skills','Keycloak.json');
   const approved=bind(JSON.parse(fs.readFileSync(config,'utf8').replace(/^\uFEFF/,'')));
   if(new URL(approved.landing).origin!==root.origin||!approved.login(new URL(t.url())))return false;
   if(await t.locator('[role=alert],#input-error,.alert-error,[aria-invalid=true],#otp,input[autocomplete=one-time-code]').count())return false;
   attempted.add(key);
   // The dedicated runner revalidates profile, origin, approved IdP and exact account in a new tab.
   try{
     const {stdout}=await exec(shell,['-NoProfile','-NonInteractive','-File',
        path.join(__dirname,'Test-K2ApplicationSessions.ps1'),'-Manifest',path.join(dir,'forms.json'),
        '-Accounts',path.resolve(accounts),'-Which',key,'-UseSavedSignIn'],
        {windowsHide:true,timeout:95000,maxBuffer:32768});
     if(!stdout.split(/\r?\n/).includes('PASS '+key+' fresh Runtime identity.'))return false;
   }catch{return false}
   if(t.isClosed()||!approved.login(new URL(t.url()))||!session(key))return false;
   report(key);
   return true;
 };
}
module.exports={isRead,trustedShell,renewReads};
