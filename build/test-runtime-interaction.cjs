const assert=require("node:assert/strict");
const {chromium}=require("playwright-core");
const {validate,run}=require("../skills/k2-smartforms/scripts/runtime-interaction.cjs");
const asset=require("node:path").resolve(__dirname,"../skills/k2-style-profiles/assets/template/case-validation.js");
const url="https://example.invalid/Runtime/Form/ABC.Report%20a%20Case/";
const validation={form:"ABC.Report a Case",trigger:"#go",invalid:"input.invalid,.invalid textarea"};
const dialog={form:validation.form,trigger:"#open",dialog:"#modal",dismiss:"#cancel"};
const body=`<main class="runtime-form">
 <input id="first"><div id="wrapper"><textarea></textarea></div>
 <input id="untouched" aria-invalid="false"><div hidden><input class="invalid"></div>
 <button id="go" name="Create Button">Submit</button>
 <button id="open">Preview</button>
 <div id="modal" role="dialog" aria-modal="true" aria-label="Review" hidden>
  <button id="cancel">Close</button><button id="other">More</button>
 </div><button>Outside</button></main>
 <script>
 const byId=id=>document.getElementById(id);
 byId("go").onclick=()=>{byId("first").classList.add("invalid");byId("wrapper").classList.add("invalid")};
 byId("first").onblur=()=>{if(byId("first").value)byId("first").classList.remove("invalid")};
 document.querySelector("textarea").onblur=e=>{if(e.target.value)byId("wrapper").classList.remove("invalid")};
 const modal=byId("modal");
 byId("open").onclick=()=>{modal.hidden=false;byId("cancel").focus()};
 byId("cancel").onclick=()=>{modal.hidden=true;if(!window.broken)byId("open").focus()};
 modal.onkeydown=e=>{
  if(!window.broken&&e.key==="Tab"){e.preventDefault();byId(e.shiftKey?"other":"cancel").focus()}
 };
 </script>`;
(async()=>{
 const browser=await chromium.launch({channel:"msedge",headless:true});
 async function test(fn){
  const p=await browser.newPage();
  try{
   await p.route("**/*",r=>r.fulfill({contentType:"text/html",body}));
   await p.goto(url);
   await fn(p,q=>q.url()===url);
  }finally{await p.close()}
 }
 try{
  const {prepare}=require("../skills/k2-smartforms/scripts/runtime-preview.cjs");
  const app={application:{styleProfile:"ABC.Style"},verification:{runtimeBaseUrl:url}};
  const base={hosting:{baseUrl:"https://example.invalid/assets",enabled:true},
    styleProfile:{systemName:"ABC.Style",files:[{source:"case-validation.js",target:"app.js",type:"js"}]}};
  const dir=require("node:path").dirname(asset);
  for(const bad of [
    {...base,hosting:{enabled:true,baseUrl:"https://other.invalid/assets"}},
    {...base,styleProfile:{...base.styleProfile,systemName:"Other"}},
    {...base,styleProfile:{...base.styleProfile,files:[{type:"js",source:"../unsafe.js",target:"app.js"}]}}
  ])assert.throws(()=>prepare(app,bad,dir));
  await test(async(p,safe)=>{
    const check=await prepare(app,base,dir)(p,safe);
    assert.throws(check);
    await p.addScriptTag({url:"https://example.invalid/assets/app.js?version=1"});
    assert.equal(check().assets,1);
    assert((await run(p,validation,safe)).passed);
  });
  assert.throws(()=>validate({...validation,script:"forbidden"}));
  await test(async(p,safe)=>{
   const before=await run(p,validation,safe);
   assert(!before.passed&&!before.liveUpdate&&!before.focusOnError&&!before.invalidSemantics);
  });
  await test(async(p,safe)=>{
   await p.addScriptTag({path:asset});await p.addScriptTag({path:asset});
   const result=await run(p,validation,safe);
   assert(result.passed&&result.invalidCount===2,JSON.stringify(result));
   assert.equal(await p.locator('[role=alert]').count(),1);
   await p.evaluate(()=>document.querySelectorAll(".invalid").forEach(n=>n.classList.remove("invalid")));
   await p.waitForTimeout(100);
   assert.equal(await p.locator("[aria-invalid=true]").count(),0);
   assert.equal(await p.locator("#untouched").getAttribute("aria-invalid"),"false");
   assert.equal(await p.locator('[role=alert]').textContent(),"");
  });
  await test(async(p,safe)=>{
   await p.addScriptTag({path:asset});
   const result=await run(p,{...validation,liveRegion:".k2-case-error-count",corrections:[
    {field:"#first",example:"Synthetic subject"},{field:"textarea",example:"Synthetic details"}]},safe);
   assert(result.passed&&result.corrected);
   assert.deepEqual(result.correctionCounts,[1,0]);
   assert(!JSON.stringify(result).includes("Synthetic"));
  });
  await test(async(p,safe)=>assert((await run(p,dialog,safe)).passed));
  await test(async(p,safe)=>{
   await p.evaluate(()=>window.broken=true);
   const bad=await run(p,dialog,safe);
   assert(!bad.focusContained&&!bad.focusReturned&&!bad.passed);
  });
  await test(async(p,safe)=>{
   await p.addScriptTag({path:asset});
   await p.evaluate(()=>document.querySelector("#go").addEventListener("click",()=>fetch("/blocked",{method:"POST"}).catch(()=>{})));
   const result=await run(p,validation,safe);
   assert(!result.passed&&result.blocked===1);
  });
  await test(async(p,safe)=>{
   await assert.rejects(run(p,validation,()=>false));
   await p.evaluate(()=>document.querySelector("#first").type="password");
   await assert.rejects(run(p,validation,safe));
  });
  console.log("PASS validation, cleared errors, modal keyboard boundaries, focus return, blocked request and sign-in guards");
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
