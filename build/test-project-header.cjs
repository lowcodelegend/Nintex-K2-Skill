// Isolated browser fixtures only. No requests leave the browser.
const assert = require("node:assert/strict");
const { chromium } = require("playwright-core");
const path = require("node:path");
const base = path.resolve(__dirname, "../skills/k2-style-profiles/assets/template");
(async () => {
  const browser = await chromium.launch({channel:"msedge",headless:true});
  try {
    const page = await browser.newPage();
    const fixture = '<main class="runtime-form"><div class="tab-box form-tabs"><ul class="tab-box-tabs"><li><button>First</button></li><li><button id="next">Next</button></li></ul><div class="panel"><div class="view"><span id="title" name="dlbApplicationTitle">Service cases</span></div></div></div></main>';
    await page.route("**/*", route => route.fulfill({contentType:"text/html",body:fixture}));
    for(const width of [360,768,1440]) {
      await page.setViewportSize({width,height:800});
      await page.goto("https://example.invalid/Runtime/Form/Test/");
      await page.evaluate(() => {
        window.original = document.querySelector("#title");
        window.clicked = 0;
        document.querySelector("#next").onclick = () => window.clicked++;
      });
      await page.addStyleTag({path:path.join(base,"project-header.css")});
      await page.addScriptTag({path:path.join(base,"project-header.js")});
      await page.waitForSelector("[data-k2-project-header] + .tab-box",{timeout:2500});
      await page.focus("#next"); await page.keyboard.press("Enter");
      assert(await page.evaluate(() => window.clicked===1 && window.original===document.querySelector("#title") &&
        document.activeElement.id==="next" && document.documentElement.scrollWidth<=innerWidth));
      await page.evaluate(() => document.querySelector(".panel").innerHTML =
        '<div class="view"><span name="dlbApplicationTitle" id="new">New</span></div>');
      await page.waitForSelector("[data-k2-project-header] #new",{timeout:2500});
      assert.equal(await page.locator(".view").count(),1);
    }
    for(const scenario of ["designer","missing","interactive","ambiguous"]) {
      await page.goto("https://example.invalid/Runtime/Form/Test/");
      await page.evaluate(s => {
        if(s==="designer") document.documentElement.classList.add("designer");
        if(s==="missing") document.querySelector("#title").removeAttribute("name");
        if(s==="interactive") document.querySelector(".view").appendChild(document.createElement("button"));
        if(s==="ambiguous") document.querySelector(".panel").appendChild(document.querySelector(".view").cloneNode(true));
      },scenario);
      await page.addScriptTag({path:path.join(base,"project-header.js")});
      await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
      assert.equal(await page.locator("[data-k2-project-header]").count(),0);
    }
    console.log("PASS header at three widths, keyboard, refresh, Designer and fallback cases");
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
