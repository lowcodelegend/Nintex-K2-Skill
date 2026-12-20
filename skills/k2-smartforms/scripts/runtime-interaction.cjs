// A single reviewed client-side interaction on a fresh disposable page.
// Leave transport disabled until the caller closes this page.
const assert=require("node:assert/strict");
function validate(c){
  assert(c && typeof c==="object" && !Array.isArray(c));
  assert(Object.keys(c).every(k=>["form","trigger","invalid","dialog","dismiss","returnTo","liveRegion","corrections"].includes(k)));
  assert(c.form && c.trigger && (c.invalid||c.dialog));
  const text=value=>typeof value==="string" && value.trim() && value.length<=300;
  for(const [key,value] of Object.entries(c))if(key!=="corrections")assert(text(value));
  if(c.corrections!==undefined){
    assert(c.invalid && c.liveRegion && Array.isArray(c.corrections) && c.corrections.length>0 && c.corrections.length<=12);
    for(const row of c.corrections)assert(row && Object.keys(row).length===2 && text(row.field) && text(row.example));
  }
  assert(c.invalid||!c.liveRegion);
  assert(c.dialog||(!c.dismiss&&!c.returnTo));
}
async function run(page,c,authorized){
  validate(c);
  const guard=async()=>assert(authorized(page)&&await page.evaluate(()=>!!document.querySelector(".runtime-form")&&
    !document.querySelector("#kc-form-login,input[type=password],input[autocomplete=one-time-code]")&&!navigator.serviceWorker?.controller));
  await guard();
  const trigger=page.locator("css="+c.trigger);
  assert.equal(await trigger.count(),1);
  assert(await trigger.isVisible());
  const modal=c.dialog&&page.locator("css="+c.dialog);
  if(modal)assert(!await modal.isVisible());
  const fields=c.invalid&&page.locator("css="+c.invalid).filter({visible:true});
  if(fields)assert.equal(await fields.count(),0);
  let blocked=0;
  await page.route("**/*",route=>{blocked++;return route.abort()});
  const session=await page.context().newCDPSession(page);
  await session.send("Network.enable");
  await session.send("Network.emulateNetworkConditions",{offline:true,latency:0,downloadThroughput:0,uploadThroughput:0});
  await page.evaluate(region=>{
    const selector='[role="alert"],[role="status"],[aria-live="polite"],[aria-live="assertive"]';
    const previous=new Map([...document.querySelectorAll(selector)].map(n=>[n,n.textContent.trim()]));
    window.__k2ObservedLiveUpdate=false;
    new MutationObserver(()=>{
      for(const n of document.querySelectorAll(selector)){
        const text=n.textContent.trim();
        if((!region||n.matches(region)) && text && text!==previous.get(n) && n.getClientRects().length &&
           !n.closest('[aria-hidden="true"],[aria-live="off"],[inert]'))window.__k2ObservedLiveUpdate=true;
        previous.set(n,text);
      }
    }).observe(document.body,{childList:true,subtree:true,characterData:true});
  },c.liveRegion);
  const result={};
  await trigger.focus();
  await guard();
  assert(await trigger.evaluate(n=>n===document.activeElement&&n.tabIndex>=0));
  await page.keyboard.press("Enter");
  if(modal){
    await modal.waitFor({state:"visible",timeout:4000});
    await page.waitForTimeout(250);
    await guard();
    const inside=()=>modal.evaluate(n=>n.contains(document.activeElement));
    result.focusEntered=await inside();
    result.namedModal=await modal.evaluate(n=>{
      const name=n.getAttribute("aria-label")?.trim()||n.getAttribute("aria-labelledby")?.split(/\s+/).some(id=>document.getElementById(id)?.textContent.trim());
      return !!name&&(n.matches("dialog:modal")||n.matches('[role=dialog][aria-modal=true],[role=alertdialog][aria-modal=true]'));
    });
    result.focusContained=result.focusEntered;
    for(const key of ["Shift+Tab","Tab"]){
      if(!result.focusContained)break;
      const boundary=await modal.evaluateHandle((n,reverse)=>{
        const items=[...n.querySelectorAll("button,a[href],input,textarea,select,[tabindex]")].filter(e=>e.tabIndex>=0&&e.getClientRects().length&&!e.matches(":disabled")&&!e.closest("[inert]"));
        return reverse?items[0]:items.at(-1);
      },key==="Shift+Tab");
      if(!boundary.asElement()){result.focusContained=false;break}
      await boundary.asElement().focus();
      await guard();
      await page.keyboard.press(key);
      await page.waitForTimeout(80);
      result.focusContained=await inside();
      await boundary.dispose();
    }
    await guard();
    if(c.dismiss){
      const close=modal.locator("css="+c.dismiss);
      assert.equal(await close.count(),1);
      await close.press("Enter");
    }else await page.keyboard.press("Escape");
    await modal.waitFor({state:"hidden",timeout:4000});
    await page.waitForTimeout(200);
    result.focusReturned=await page.locator("css="+(c.returnTo||c.trigger)).evaluate(n=>n===document.activeElement);
  }
  if(fields){
    await fields.first().waitFor({state:"visible",timeout:4000});
    await page.waitForTimeout(350);
    await guard();
    Object.assign(result,await fields.evaluateAll(nodes=>({
      invalidCount:nodes.length,
      invalidSemantics:nodes.length>0&&nodes.every(e=>e.getAttribute("aria-invalid")==="true"),
      focusOnError:nodes.length>0&&nodes[0].contains(document.activeElement),
      liveUpdate:window.__k2ObservedLiveUpdate===true
    })));
    if(c.corrections && result.invalidSemantics && result.focusOnError && result.liveUpdate){
      result.correctionCounts=[];
      const region=page.locator("css="+c.liveRegion);
      let previous=result.invalidCount;
      for(const row of c.corrections){
        await guard();
        const field=page.locator("css="+row.field);
        assert.equal(await field.count(),1);
        assert(await field.evaluate(n=>n.matches('input[type=text],input:not([type]),textarea')&&
          n.closest(".runtime-form")&&n.getAttribute("aria-invalid")==="true"&&!n.matches("[autocomplete=one-time-code]")));
        await field.fill(row.example);
        await page.keyboard.press("Tab");
        await page.waitForTimeout(450);
        await guard();
        const remaining=await fields.count();
        result.correctionCounts.push(remaining);
        const cleared=await field.evaluate(n=>n.getAttribute("aria-invalid")!=="true");
        const hasMessage=await region.count()===1 && await region.evaluate(n=>!!n.textContent.trim());
        if(remaining!==previous-1||!cleared||hasMessage!==(remaining>0)){result.corrected=false;break}
        previous=remaining;
      }
      result.corrected=result.corrected!==false && previous===0;
    }
  }
  await guard();
  return {...result,blocked,passed:blocked===0&&!Object.values(result).includes(false)};
}
module.exports={validate,run};
