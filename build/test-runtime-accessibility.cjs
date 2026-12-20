const assert=require("node:assert/strict");
const {chromium}=require("playwright-core");
const audit=require("../skills/k2-smartforms/scripts/runtime-accessibility.cjs");
(async()=>{
 const browser=await chromium.launch({channel:"msedge",headless:true});
 try{
  const p=await browser.newPage();
  await p.route("**/*",route=>route.abort());
  await p.setContent('<main class="runtime-form"><label for="t">Subject</label><input id="t" value="private-sentinel"><button>Save</button></main>');
  const clean=await audit(p,()=>true);
  assert(!clean.violations.length);
  assert.deepEqual(clean.trace.map(x=>x.type),["input","button"]);
  assert(!JSON.stringify(clean).includes("private-sentinel"));
  await p.setContent('<main class="runtime-form"><input value="private-sentinel"><button></button><span style="color:#eee;background:#fff">Low contrast</span></main>');
  const broken=await audit(p,()=>true);
  for(const rule of ["label","button-name","color-contrast"])assert(broken.violations.some(v=>v.rule===rule));
  assert(!JSON.stringify(broken).includes("private-sentinel"));
  await assert.rejects(audit(p,()=>false));
  await p.setContent('<main class="runtime-form"><input type="password"></main>');
  await assert.rejects(audit(p,()=>true));
  const base=require("node:path").resolve(__dirname,"../skills/k2-style-profiles/assets/template");
  const grid='<div class="runtime-form"><div name="ABC.Orders"><div class="quickSearch"><div class="filterTxt"><input class="input-control"></div></div><div class="grid-paging-control"><input class="input-control" aria-label="Existing"></div></div><div name="XYZ.Other"><div class="grid-paging-control"><input class="input-control"></div></div></div>';
  await p.route("https://example.invalid/**",route=>route.fulfill({contentType:"text/html",body:grid}));
  await p.goto("https://example.invalid/Runtime/Form/ABC.Orders/");
  const load=()=>p.addScriptTag({path:base+"/case-accessibility.js"});
  await load();await load();
  assert.equal(await p.locator("input").nth(0).getAttribute("aria-label"),"Search Orders");
  assert.equal(await p.locator("input").nth(1).getAttribute("aria-label"),"Existing");
  assert.equal(await p.locator("input").nth(2).getAttribute("aria-label"),null);
  await p.locator(".grid-paging-control").first().evaluate(e=>e.innerHTML='<input class="input-control">');
  await p.getByLabel("Page number for Orders").waitFor({timeout:1500});
  await p.reload();
  await p.evaluate(()=>document.documentElement.classList.add("designer"));
  await load();
  assert.equal(await p.locator("input").nth(0).getAttribute("aria-label"),null);
  console.log("PASS native grid controls, refresh, existing labels, foreign Views and Designer isolation");
  console.log("PASS keyboard order, label, contrast, button, origin, sign-in and private-value checks");
 }finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});
