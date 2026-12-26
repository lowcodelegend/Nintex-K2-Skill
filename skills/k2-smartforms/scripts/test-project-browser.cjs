'use strict';
// Offline check of the page helper against a small imitation of K2's Runtime markup.
const assert=require('node:assert');
const {chromium}=require('playwright-core');
const {page}=require('./ProjectBrowser.cjs');
const html=`<!doctype html><style>
body.busy::before{content:"";position:fixed;inset:0;z-index:99;pointer-events:none;background:#123}
.host .menu{display:none}.host.open .menu{display:block}</style>
<body class="busy"><div class="runtime-form"><ul><li><span class="tab-text">Home</span></li><li><span class="tab-text">Claims</span></li></ul>
<div class="view"><input name="txtTitle"><textarea name="txtWhy"></textarea>
<div class="host" name="ddlKind host"><a class="dropdown" href="#">pick</a><b></b><div class="menu"><div>Travel</div><div>Hotel</div></div></div>
<a name="btnSend" href="#">Send</a><a name="btnOff" class="disabled" href="#">Off</a><span name="outState">Draft</span></div>
<div class="popup" hidden><p>Enter a title.</p><a href="#">OK</a></div></div>
<script>
const q=s=>document.querySelector(s),box=q('.popup');
document.querySelectorAll('.tab-text').forEach(e=>e.onclick=()=>document.title=e.textContent);
q('.dropdown').onclick=()=>q('.host').classList.add('open');
document.querySelectorAll('.menu div').forEach(e=>e.onclick=()=>{q('.host b').textContent=e.textContent;q('.host').classList.remove('open')});
// Only a real change event reaches the model, as in K2.
let model='';q('[name=txtTitle]').onchange=e=>model=e.target.value;
q('[name=btnSend]').onclick=()=>{if(model)q('[name=outState]').textContent='Sent '+model;else box.hidden=false};
box.querySelector('a').onclick=()=>box.hidden=true;
</script>`;
(async()=>{
  const browser=await chromium.launch({channel:'msedge',headless:true});
  try{
    const t=await browser.newPage();t.setDefaultTimeout(4000);
    await t.setContent(html);
    const p=page(t,{coverMs:600});
    await assert.rejects(p.read(),/cover/);
    await assert.rejects(p.shot('unused.png'),/cover/);
    await t.evaluate(()=>document.body.classList.remove('busy'));
    await p.tab('Claims');assert.equal(await t.title(),'Claims');
    await assert.rejects(p.tab('Missing'),/one tab/);
    assert.match(await p.click('btnSend'),/Enter a title/);
    await p.fill('txtTitle','Trip');await p.fill('txtWhy','Visit');await p.fill('ddlKind','Hotel');
    assert.equal(await t.locator('.host b').innerText(),'Hotel');
    assert.equal(await p.value('txtTitle'),'Trip');
    assert.equal(await p.click('btnSend'),'');
    assert.equal(await p.value('outState'),'Sent Trip');
    assert.match(await p.read(),/Visit/);
    assert.equal(await p.enabled('btnSend'),true);assert.equal(await p.enabled('btnOff'),false);
    await t.evaluate(()=>{const e=document.createElement('div');e.style='position:fixed;inset:0;background:#fff;z-index:9';document.body.append(e)});
    await assert.rejects(p.read(),/cover/);
    console.log('Project browser helper checks passed.');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)});
