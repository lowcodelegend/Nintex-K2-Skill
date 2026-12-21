'use strict';
// A freshly published Runtime Home can serve a sequence of 200 documents before
// the first View appears. Allow an extra wait for that sequence only. Never navigate.
function observeHome(page,url) {
 if(url.protocol!=='https:'||url.search||url.hash||url.username||url.password||
    !/^\/Runtime\/Form\/[A-Z]{3,4}\.(?:Home|Desk)\/$/.test(url.pathname))throw Error('Expected a plain trial Home or Desk read.');
 let refreshes=0,prevent=false;
 const inspect=r=>{
   if(r.request().resourceType()!=='document'||r.frame()!==page.mainFrame())return;
   if(r.url()!==url.href||r.status()!==200||r.request().method()!=='GET'){prevent=true;return}
   refreshes++;
 };
 page.on('response',inspect);
 return {
  async wait(ms=20000,extension=25000){
   const form=page.locator('.runtime-form .view:visible').first();
   try{await form.waitFor({timeout:ms})}
   catch(error){
    if(error.name!=='TimeoutError'||prevent||refreshes<2||page.isClosed()||page.url()!==url.href)throw error;
    await form.waitFor({timeout:extension});
    if(prevent||page.url()!==url.href)throw Error('Runtime changed during warm-up.');
    return 'extended';
   }
   return 'normal';
  },
  stop:()=>page.off('response',inspect)
 };
}
module.exports={observeHome};
