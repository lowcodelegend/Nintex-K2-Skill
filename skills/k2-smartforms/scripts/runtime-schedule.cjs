'use strict';
const assert=require('node:assert/strict');

// Attach before navigation so that missing registration assets fail even if an empty DOM renders.
function watchAssets(page, root, tag) {
  const seen={scripts:0, styles:0, failed:0, exceptions:0};
  function kind(url) {
    const u=new URL(url);
    if(u.origin!==root.origin || u.searchParams.get('controlName')!==tag)return;
    return {GETCUSTOMCONTROLSCRIPTFILE:'scripts',GETCUSTOMCONTROLSTYLEFILE:'styles'}[u.searchParams.get('method')];
  }
  page.on('pageerror',()=>seen.exceptions++);
  page.on('requestfailed',r=>{if(kind(r.url()))seen.failed++});
  page.on('response',r=>{
    const key=kind(r.url());
    if(key){seen[key]++; if(r.status()>=400)seen.failed++}
  });
  return seen;
}

async function checkSchedule(page, tag, assets) {
  const host=page.locator(tag);
  await host.waitFor({state:'visible'});
  await page.waitForFunction(name=>{
    const e=document.querySelector(name);
    return e && !e._busy && !e._rendering && (!e.LoadOnVisible||e._loaded) &&
      e.shadowRoot?.querySelector('.board') && (e.shadowRoot.querySelector('.empty')||e.shadowRoot.querySelector('.bar'));
  },tag,{timeout:12000});
  const state=await host.evaluate(e=>{
    const root=e.shadowRoot;
    const board=root.querySelector('.board');
    const style=getComputedStyle(board);
    const tasks=Array.from(root.querySelectorAll('button.task'));
    const bars=Array.from(root.querySelectorAll('.bar'));
    const resources=Array.from(root.querySelectorAll('style[data-id]')).map(node=>{
      const raw=node.sheet?.cssRules?.[0]?.href;
      if(!raw)return false;
      const url=new URL(raw,location.href);
      return url.origin===location.origin&&url.searchParams.get('controlName')===e.localName&&
        url.searchParams.get('fileName')?.startsWith(e.localName+'-');
    });
    return {returned:e.Data?.length,rendered:tasks.length,bars:bars.length,
      drawable:bars.every(el=>el.getBoundingClientRect().width>0&&el.getBoundingClientRect().height>0&&getComputedStyle(el).visibility==='visible'),
      empty:!!root.querySelector('.empty'),warning:!!root.querySelector('.notice')||!!e._styleFailure,
      layout:style.display==='flex'&&style.flexDirection==='column'&&board.clientWidth>0&&board.clientHeight>0,
      ownStyles:resources.length>0&&resources.every(Boolean),
      overflow:Math.max(0,document.documentElement.scrollWidth-innerWidth)};
  });
  assert(assets.styles>0&&assets.scripts>0&&!assets.failed&&!assets.exceptions,'Schedule resource load failed');
  assert(state.ownStyles&&state.layout&&state.drawable&&!state.warning&&state.overflow<=1,'Schedule styling or layout failed');
  assert(state.returned===state.rendered&&state.bars===state.rendered&&state.empty===(state.returned===0),'Schedule data did not render');
  assert.equal(await page.locator('.popup.error-message:visible').count(),0);
  return {...state,...assets};
}
module.exports={watchAssets,checkSchedule};
