// Disposable, empty multi-line quote only. No request contents or session state are recorded.
const assert=require('node:assert/strict');
module.exports=async function basket(page,safe,mark,beforeWrite){
 const url=page.url(), n=(p,k)=>p.locator('[name="'+k+'"]');
 const guard=async p=>assert(safe(p)&&p.url()===url&&!await p.locator('input[type=password],.popup.error-message:visible,#ErrorPage500').count());
 const field=(p,k)=>n(p,k+' Text Box');
 const click=async(p,k)=>{await p.bringToFront();await guard(p);await n(p,'btnQuote'+k).click();};
 const text=async(p,k,expected)=>{
   await p.waitForFunction(([key,value])=>document.querySelector('[name="out'+key+'"]')?.innerText.trim()===value,[k,expected],{timeout:11000});
 };
 const quote=async(p,total)=>{
   await text(p,'Total',total);await p.waitForTimeout(450);await guard(p);
 };
 const pick=async(p,index,value)=>{
    await p.bringToFront();await guard(p);const picker=p.locator('a.dropdown:visible').nth(index);
    await picker.evaluate(e=>e.scrollIntoView({block:'center',behavior:'instant'}));
    await picker.click();
    await p.getByText(value,{exact:true}).filter({visible:true}).last().click();await p.waitForTimeout(420);
 };
 const set=async(p,key,value)=>{await p.bringToFront();await field(p,key).click();await p.keyboard.press('Control+a');await p.keyboard.press('Backspace');await p.keyboard.type(value,{delay:27});await p.keyboard.press('Tab');await p.waitForTimeout(380)};
 const error=async(p,reason)=>{
   await p.locator('.popup.error-message:visible').first().waitFor({timeout:10000});
   const message=(await p.locator('body').innerText()).replace(/\s+/g,' ');
   assert(message.includes(reason));
   await p.getByText('OK',{exact:true}).filter({visible:true}).last().click();await p.waitForTimeout(450);
 };
 const desk=async p=>{await pick(p,1,'Office chair');await pick(p,2,'Mesh back');await set(p,'Units','2')};
 const mobile=async p=>{await pick(p,0,'Mobile devices');await pick(p,1,'Tablet computer');await pick(p,2,'Wi-Fi only')};
 const launch=async p=>{await p.goto(url,{waitUntil:'domcontentloaded'});await n(p,'btnQuoteSet').waitFor();};
 const reason=()=>field(page,'Justification').isVisible();
 await quote(page,'0.00');assert(!await reason());
 assert.equal((await n(page,'outRevision').textContent()).trim(),'0');
 assert.equal((await n(page,'outStage').textContent()).trim(),'Draft');
 const other=await page.context().newPage();other.setDefaultTimeout(6500);
 try{
   await launch(other);await quote(other,'0.00');await desk(other);
   await mobile(page);await set(page,'Units','5');await set(page,'DeliverySite','Synthetic office');
   beforeWrite();await click(page,'Set');await error(page,'Provide delivery instructions');
   await quote(page,'0.00');mark('conditional delivery rejected');
   await set(page,'Units','3');await click(page,'Set');await quote(page,'37.05');
   assert(await page.getByText("Wi-Fi only",{exact:true}).count()>=1);
   mark('first line saved');
   await click(other,'Set');await error(other,'Quote changed');
   await click(other,'Read');await quote(other,'37.05');mark('stale writer rejected and refreshed');
   await click(other,'Set');await quote(other,'127.45');
   await click(page,'Read');await quote(page,'127.45');assert(await reason());
   await click(page,'Submit');await error(page,'Enter a justification');mark('high value justification required');
   await click(page,'Remove');await quote(page,'90.40');assert(!await reason());
   await set(page,'Units','2');await click(page,'Set');await quote(page,'115.10');
   await set(page,'Units','4');await click(page,'Set');await quote(page,'139.80');
   assert(await reason());mark('remove, add and replace with recalculated threshold');
   await set(page,'Justification','Synthetic approval for two teams');
   // Pause only this tab's completed K2 response. Never issue a second HTTP request.
   const cdp=await page.context().newCDPSession(page);
   let dropped=false,failed=false;
   const handler=async event=>{
     const requestId=event.requestId;
     try{
       if(!dropped&&event.request.method==="POST"&&event.responseStatusCode===200&&
          new URL(event.request.url).origin===new URL(url).origin){
          await cdp.send("Fetch.failRequest",{requestId,errorReason:"Failed"});
          dropped=true;
       }else await cdp.send("Fetch.continueRequest",{requestId});
     }catch{failed=true}
   };
   cdp.on("Fetch.requestPaused",handler);
   try{
     await cdp.send("Fetch.enable",{patterns:[{urlPattern:new URL(url).origin+"/*/AjaxCall.ashx*",requestStage:"Response"}]});
     await click(page,'Submit');
     for(let i=0;i<100&&!dropped&&!failed;i++)await page.waitForTimeout(100);
     assert(dropped&&!failed);
   }finally{await cdp.send("Fetch.disable");await cdp.detach()}
   // Use a separate, clean read, never replay Submit after a missing acknowledgement.
   await launch(other);await quote(other,'139.80');await text(other,'Stage','Submitted');
   for(const action of ['Set','Remove','Submit']){
      assert(await n(other,'btnQuote'+action).evaluate(e=>e.matches(':disabled,.disabled,[aria-disabled="true"]')||!!e.closest('.disabled')));
   }
   assert(await field(other,'Units').isDisabled());
   await other.setViewportSize({width:360,height:880});await other.waitForTimeout(450);
   assert(await other.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1));
   mark('submitted once, response dropped, verified locked quote from fresh read');
 }catch(e){console.error(e.name,e.stack.split("\n").find(l=>l.includes("runtime-basket.cjs:"))?.split("runtime-basket.cjs:").pop());throw e}finally{if(!other.isClosed()&&safe(other))await other.close()}
};
