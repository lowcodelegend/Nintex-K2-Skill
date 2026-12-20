// Read the portable report without contacting the server or following any links.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const {chromium} = require("playwright-core");

async function test() {
  const [data, file] = process.argv.slice(2);
  assert(file && data, "Pass the joint report JSON and the rendered HTML paths.");
  const read = path => fs.readFileSync(path, "utf8").replace(/^\uFEFF/, "");
  const review = JSON.parse(read(data)), html = read(file);
  const all = review.runs.flatMap(r => r.findings);
  const simulations = all.filter(f => f.boundary === "simulation");
  const browser = await chromium.launch({channel: "msedge", headless: true});
  try {
    const page = await browser.newPage(), errors = [];
    page.on("pageerror", () => errors.push("page error"));
    await page.route("**/*", r => { errors.push("resource request"); return r.abort(); });
    await page.setContent(html);
    const locator = s => page.locator(s);
    const visible = () => locator("#list details:visible").count();
    assert.equal(await visible(), all.length);
    assert.equal(await locator("article").count(), 3);
    const prior = review.interrupted || [];
    const history = locator("section").filter({hasText:"Attempt history"});
    assert.equal(await history.locator("li").count(), prior.length);
    for (const previous of prior) {
      assert.equal(await history.locator("li").filter({hasText:previous.code+" ·"}).count(),1);
    }
    assert.equal(await locator("footer code").textContent(), review.revision);
    assert.equal(await locator(".panel table").nth(1).locator("tbody tr").count(),
                 review.runs.reduce((sum, run) => sum + run.waves.length, 0));
    for (const width of [1366,768,375,320]) {
      await page.setViewportSize({width, height: 840});
      const overflow = () => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      assert(await overflow() <= 1, "Check layout at " + width);
      await page.evaluate(() => {for (const el of document.querySelectorAll("details")) el.open=true;});
      assert(await overflow() <= 1, "Check expanded text at " + width);
      await page.evaluate(() => {for (const el of document.querySelectorAll("details")) el.open=false;});
    }
    const pictures = locator("button.zoom");
    assert([0,3].includes(await pictures.count()));
    for(const btn of await pictures.all()) {
      await btn.press("Enter");
      const img = locator("dialog[open] img");
      await img.evaluate(el => el.decode());
      assert(await img.evaluate(el => el.naturalWidth > 0 && el.alt.length > 0));
      await page.keyboard.press("Escape");
      assert(!await locator("dialog").isVisible());
      assert(await btn.evaluate(el => el===document.activeElement));
    }
    assert([0,3].includes(await locator(".request").count()));
    if (await locator("a").count()) {
      const current = review.runs.find(r => !r.retired);
      assert.equal(await locator("a").count(), 1);
      const link = new URL(await locator("a").getAttribute("href"));
      assert.equal(link.protocol,"https:");
      assert.equal(link.pathname,"/Runtime/Form/"+current.code+".Home/");
    }
    await page.selectOption("#boundary", "simulation");
    assert.equal(await visible(), simulations.length);
    await page.fill("#search","nonexistent-search-000");
    assert.equal(await visible(), 0);
    for (const run of review.runs) {
      for (const phase of new Set(run.findings.map(f=>f.phase))) {
        const button = locator('.jump[data-kind="'+run.kind+'"][data-phase="'+phase+'"]');
        await button.press("Enter");
        assert.equal(await page.evaluate(()=>document.activeElement.id),"evidence");
        assert.equal(await visible(),run.findings.filter(f=>f.phase===phase).length);
      }
    }
    await page.click("#clear");
    assert.equal(await visible(),all.length);
    await locator("#list summary").first().press("Enter");
    assert.equal(await locator("#list details[open]").count(),1);
    assert.deepEqual(errors,[]);
    console.log("PASS report counts, images, filters, keyboard, four widths and offline rendering");
  } finally {
    await browser.close();
  }
}
test().catch(error => {console.error(error.message); process.exitCode=1;});
