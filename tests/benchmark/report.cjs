'use strict';
// Portable report test, against a generated fake model with deliberately awkward text.
const assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright-core');
(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true});
 try{
  const page=await browser.newPage();
  const errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  page.setDefaultTimeout(5000);
  await page.route('**/*',r=>{
   if(r.request().url().startsWith('file:'))return r.continue();
   errors.push('Network access');return r.abort();
  });
  await page.goto(pathToFileURL(process.argv[2]).href);
  assert.equal(await page.locator('#count').innerText(),'50 of 50');
  assert.equal(await page.locator('#criteria tr:not(.section) td:first-child').count(),50);
  assert.equal(await page.locator('nav a[download]').count(),5);
  if(process.argv[3]==='partial'){
   assert.match(await page.locator('#gate').innerText(),/Time expired during data authoring/);
   for(const id of ['runs','tasks','attempts'])assert.match(await page.locator('#'+id).textContent(),/≥50/);
   assert.equal(await page.locator('#runs strong').innerText(),'—');
   assert.equal(await page.locator('#runs td').nth(3).innerText(),'—');
   assert.deepEqual(errors,[]);
   return;
  }
  assert.equal(await page.locator('#title b').count(),0);
  assert.match(await page.locator('#title').innerText(),/<\/script><b>/);
  await page.click('#findings button[data-status="unverified"]');
  assert.equal(await page.locator('#status').inputValue(),'unverified');
  assert.equal(await page.evaluate(()=>document.activeElement.id),'requirements');
  await page.click('#reset');
  await page.selectOption('#source','application');
  assert.equal(await page.locator('#count').innerText(),'25 of 50');
  await page.check('#critical');
  assert.ok(parseInt(await page.locator('#count').innerText())>0);
  await page.fill('#search','G5');
  assert.equal(await page.locator('#count').innerText(),'1 of 50');
  await page.click('#reset');
  assert.equal(await page.locator('#count').innerText(),'50 of 50');
  await page.check('#diff');
  assert.equal(await page.locator('#count').innerText(),'1 of 50');
  assert.match(await page.locator('#criteria tbody').innerText(),/G2/);
  await page.click('#runs button[data-id="1"]');
  assert.equal(await page.locator('#title').innerText(),'Other (TRB)');
  assert.equal(await page.locator('#criteria tbody tr:not(.section) .pill').first().innerText(),'Broken');
  await page.click('#reset');
  assert.equal(await page.locator('#count').innerText(),'50 of 50');
  await page.click('#ledger summary');
  assert.match(await page.locator('#attempts').innerText(),/Gained A1/);
  assert.match(await page.locator('#attempts').innerText(),/Lost A1/);
  assert.match(await page.locator('#attempts').innerText(),/Missing mapping/);
  await page.setViewportSize({width:390,height:844});
  assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=390));
  assert.deepEqual(errors,[]);
  console.log('Verified filtering, attempt diagnostics, output escaping and phone width.');
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
