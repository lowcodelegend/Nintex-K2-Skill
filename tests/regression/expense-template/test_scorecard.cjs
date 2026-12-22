// Exercise the offline scorecard with synthetic cards only. No K2 connection, credentials or inference.
const assert = require('node:assert/strict');
const {pathToFileURL} = require('node:url');
const {chromium} = require('playwright-core');

async function main() {
  const path = process.argv[2];
  assert(path, 'Give the generated HTML test fixture.');
  const browser = await chromium.launch({channel:'msedge',headless:true});
  try {
    const page = await browser.newPage();
    page.setDefaultTimeout(3500);
    const errors = [];
    page.on('pageerror', e=>errors.push(e.message));
    await page.route('**/*', r=>{
      if (r.request().url().startsWith('file:')) return r.continue();
      errors.push('Unexpected network request');
      return r.abort();
    });
    await page.goto(pathToFileURL(path).href);
    const pageOverflow=()=>page.evaluate(()=>document.documentElement.scrollWidth-innerWidth);
    const at=target=>page.locator(target);
    assert.equal(await at('#score').innerText(),'98%');
    assert.equal(await at('.item').count(),50);
    assert.equal(await at('#verdict').innerText(),'Critical failure');
    assert.match(await at('#baseline').innerText(),/-2 percentage points/);
    assert.match(await at('#issues').innerText(),/G4/);
    await at('#baseline button').click();
    assert.equal(await at('.item').count(),1);
    assert.match(await at('.item').innerText(), /pending claim/);
    await at('#reset').click();
    await at('#filter').selectOption('unverified');
    assert.equal(await at('.item').count(),0);
    await at('#reset').click();
    await at('.metric.broken').click();
    assert.equal(await at('.item').count(),1);
    await at('#reset').click();
    await at('#find').fill('pending claim');
    assert.equal(await at('.item').count(),1);
    await at('#reset').click();
    await at('.domain').nth(2).click();
    assert.equal(await at('.item').count(),5);
    await at('#reset').click();
    await at('#toggle').click();
    assert.equal(await at('#matrix tbody tr').count(),81);
    assert.match(await at('#briefChecks').innerText(),/10 of 10 passed/);
    assert.match(await at('#applicationChecks').innerText(),/39 of 40 passed/);
    assert.match(await at('#matrix').innerText(),/Total tokens\s+1,240/);
    assert.match(await at('#costStats').innerText(),/1,240/);
    assert.match(await at('#tokenSummary').innerText(),/Cached 420/);
    await at('#tasks summary').click();
    assert.equal(await at('#timings tbody tr').count(),3);
    assert.match(await at('#timings .alert').innerText(),/invalid/);
    assert.match(await at('#coverage').innerText(),/2 of 2 model calls/);
    assert.match(await at('#timings tfoot').innerText(),/1,240/);
    assert.equal(await at('#matrix thead th').count(),3);
    for (const width of [1366,768,375,320]){
      await page.setViewportSize({width,height:830});
      assert(await pageOverflow()<=1,'Horizontal overflow at '+width);
      await page.evaluate(()=>{document.querySelectorAll('details').forEach(el=>el.open=true)});
      assert(await pageOverflow()<=1,'Expanded details overflow at '+width);
      await page.evaluate(()=>{document.querySelectorAll('details').forEach(el=>el.open=false)});
    }
    await at('#toggle').click();
    await at('#attempt').selectOption('1');
    assert.equal(await at('#score').innerText(),'100%');
    assert.match(await at('#applicationChecks').innerText(),/40 of 40 passed/);
    assert.equal(await at('.item').count(),50);
    assert.equal(await at('#issues').isVisible(),false);
    await at('#filter').selectOption('critical');
    assert((await at('.item').count())>10);
    assert.deepEqual(errors,[]);
    console.log('PASS comparison, delta, gaps, area, critical, filtering, 4 widths and no network requests.');
  } finally {
    await browser.close();
  }
}
main().catch(error=>{console.error(error.message);process.exitCode=1;});
