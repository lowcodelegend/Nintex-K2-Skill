'use strict';
const fs=require('node:fs'),path=require('node:path');
const {check,until}=require('./RuntimeChecks.cjs');

// Attaching to a persistent Edge profile can leave downloads under the interactive
// browser's Downloads folder. Scope one download to a new directory, tie it to
// this Form and the exact synthetic filename, then restore browser defaults.
async function verifyDownload(page,control,folder,name,bytes,inline=false){
 const cdp=await page.context().browser().newBrowserCDPSession();
 const dir=fs.mkdtempSync(path.join(path.resolve(folder),'transfer-'));
 const origin=new URL(page.url()).origin;
 let guid,done=false,failed=false,owned=null;
 try{
   cdp.on('Browser.downloadWillBegin',e=>{
     const u=new URL(e.url);
     if(guid||e.suggestedFilename!==name||u.origin!==origin||!/^\/Runtime\/(?:Runtime\/)?File\.ashx$/i.test(u.pathname)||
       !/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(e.guid)){failed=true;return}
     guid=e.guid;owned=path.join(dir,guid);
   });
   cdp.on('Browser.downloadProgress',e=>{
     if(e.guid!==guid)return;
     if(e.state==='completed')done=true;
     if(e.state==='canceled')failed=true;
   });
   await cdp.send('Browser.setDownloadBehavior',{behavior:'allowAndName',downloadPath:dir,eventsEnabled:true});
   const event=page.waitForEvent('download',{timeout:12500}).catch(()=>null);
   await (inline?control:control.locator('.file-label')).click();
   const download=await event;
   check(download && download.suggestedFilename()===name,'Unexpected file download.');
   await until(()=>failed||done && owned && fs.existsSync(owned),'Edge did not complete the expected file.',13000);
   check(!failed&&done&&owned&&path.dirname(owned)===dir,'Unexpected or failed browser transfer.');
   const source=fs.lstatSync(owned);
   check(source.isFile() && !source.isSymbolicLink() && source.size<=1048576,'Unsafe download target.');
   const buffer=fs.readFileSync(owned);
   check(buffer.equals(Buffer.from(bytes)),'Downloaded bytes differ for '+name+'.');
   return {bytes:buffer.length,sha256:require('node:crypto').createHash('sha256').update(buffer).digest('hex')};
 }finally{
   try{await cdp.send('Browser.setDownloadBehavior',{behavior:'default',eventsEnabled:true})}
   finally{
     await cdp.detach().catch(()=>{});
     if(done&&owned&&path.dirname(owned)===dir&&fs.existsSync(owned)&&fs.lstatSync(owned).isFile())fs.unlinkSync(owned);
     if(!fs.readdirSync(dir).length)fs.rmdirSync(dir);
   }
 }
}
module.exports={verifyDownload};
