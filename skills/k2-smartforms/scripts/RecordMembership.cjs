'use strict';
const path=require('node:path'),fs=require('node:fs'),{execFile}=require('node:child_process');
const {promisify}=require('node:util');
const {check,until}=require('./RuntimeChecks.cjs');
// Run only inside the confirmed investigation fixture. No credentials or caller-controlled commands.
async function challenge(x,record,profile,shell){
 const {peer,home,mark,step,dir,code}=x;
 check(!x.expense&&/^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/.test(profile)&&path.isAbsolute(shell)&&
   path.basename(shell).toLowerCase()==='pwsh.exe','Pass a validated K2 environment and PowerShell 7 host.');
 const script=path.resolve(__dirname,'../../k2-builder/scripts/Invoke-K2ReviewerTrial.ps1');
 const marker=path.join(dir,'reviewer-trial.json');
 const phase=async action=>{
   try{
     await promisify(execFile)(shell,['-NoProfile','-NonInteractive','-File',script,action,'-Directory',dir,
        '-EnvironmentName',profile,'-Confirm'],{windowsHide:true});
   }catch{
     throw Error('Reviewer '+action+' failed. Inspect membership and the trial journal before continuing.');
   }
 };
 step('temporary reviewer removal');
 check(!fs.existsSync(marker),'Restore prior membership first.');
 await phase('Plan');
 try{
   await phase('Suspend');
   if(record){
     // A read, never an exploratory write. The subject may still have the record open.
     await record.tab('Case');
     await record.error('Reload',/no application role|not authorized|permission|access denied|does not have .* rights/i);
   }
   const page=await peer.open(code+'.Home',{},true);
   await until(async()=>/no application role|not authorized|authorized to run|permission|access denied|does not have .* rights/i.test(await page.locator('body').innerText()),
     'No explicit K2 or business denial after role change.');
   check(!await page.getByText(x.title,{exact:true}).first().isVisible(),'Record visible after reviewer removal.');
   await page.close();
 }finally{
   if(fs.existsSync(marker))await phase('Restore');
 }
 check(!fs.existsSync(marker),'Restore the original reviewer.');
 const restored=await home(peer);
 if(record){await restored.seen(x.title);await restored.open()}
 await restored.t.close();
 mark('role reassignment, access denied and verified restoration',{openRecord:Boolean(record)});
}
module.exports={challenge};
