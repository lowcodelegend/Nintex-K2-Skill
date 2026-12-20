// Check the project label independently of K2. A split badge can pass a page-width check.
"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {chromium} = require("playwright-core");
const {projectBadge} = require("../skills/k2-smartforms/scripts/WorkspaceChecks.cjs");
const css = fs.readFileSync(path.join(__dirname, "../skills/k2-style-profiles/assets/workspace/workspace.css"), "utf8");
(async () => {
  const browser = await chromium.launch({channel:"msedge", headless:true});
  try {
    const page = await browser.newPage();
    for (const [code, text] of [
      ["WHO","Warehouse supplies"], ["WWWW","Warehousing and transport reimbursements"],
      ["SITE","WarehousingLogisticsShipmentVerification"]
    ]) {
      const sample = '<div data-k2-project-header="' + code + '"><span name="dlbApplicationTitle">'+text+'</span></div>';
      await page.setContent('<style>body{margin:0 48px;font:16px Segoe UI}</style><main class="runtime-form" data-k2-workspace="'+code+'">'+sample+'</main><section>'+sample.replace(text,'Other workspace')+'</section>');
      await page.addStyleTag({content:css.replaceAll("__CODE__",code)});
      for(const width of [320,359,360,375,768,1366]){
        await page.setViewportSize({width, height:800});
        assert.equal(await projectBadge(page),1);
        assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
        assert.equal(await page.locator("section span").evaluate(el=>getComputedStyle(el,"::before").content),"none");
      }
      await page.evaluate(()=>document.documentElement.classList.add("designer"));
      assert.equal(await page.locator("main span").evaluate(el=>getComputedStyle(el,"::before").content),"none");
      await page.evaluate(()=>document.documentElement.classList.remove("designer"));
      await page.addStyleTag({content:'main [name]::before{white-space:normal!important;overflow-wrap:anywhere!important;width:14px!important}'});
      await assert.rejects(projectBadge(page),/badge/);
    }
    console.log("PASS three project headers at six widths, native isolation, Designer exclusion and split badge rejection");
  } finally {
    await browser.close();
  }
})().catch(e=>{console.error(e.message);process.exitCode=1;});
