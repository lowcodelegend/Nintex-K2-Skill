'use strict';
const path=require('node:path');
const {journey,check,until,wait,json}=require('./RuntimeChecks.cjs');
journey(async({dir,spec,code,contract,as,mark,step,folder})=>{
  const ticket=json(path.join(folder,'test.json.paging.json'));
  check(contract.kind==='register'&&ticket.code===code&&/^Page[0-9a-f]{10}$/.test(ticket.marker),'Mismatched seed receipt.');
  const t=await (await as('owner')).open(code+'.Home');
  const view=require('./RegisterList.cjs').list(t);
  const names=[code+' Wide display', ...Array.from({length:23},(_,n)=>ticket.marker+' '+String(n+1).padStart(2,'0'))];
  const rows=async()=> (await view.locator('.grid-content-cell-wrapper:visible span').allTextContents()).filter(x=>names.includes(x));
  const button=side=>view.locator('a.paging-'+side+':visible').first();
  const visit=async(side,size,exclude=[])=>{
    if(side){await button(side).click();await wait(260)}
    await until(async()=>{const r=await rows();return r.length===size&&r.every(n=>!exclude.includes(n))},'Unexpected page size or repeated page');
    return rows();
  };
  step('read all pages');
  if(spec.application.styleProfile){
    await t.setViewportSize({width:375,height:844});await wait(520);
    const next=button('right');
    check(!/disabled/.test(await next.getAttribute('class')),'Next page is disabled before the boundary.');
    await next.scrollIntoViewIfNeeded();
    const box=await next.boundingBox();
    check(box.x>=0&&box.x+box.width<=376&&box.width>=32&&box.height>=32,'Next page action clipped');
    await t.screenshot({path:path.join(folder,'active-pager.png')});
    mark('enabled styled pager within 375px');
  }
  const a=await visit(null,10),b=await visit('right',10,a),c=await visit('right',4,a.concat(b));
  check(names.every(n=>a.concat(b,c).includes(n)),'Duplicate or missing rows.');
  check((await button('right').getAttribute('class')).includes('disabled'),'Missing last page boundary.');
  const d=await visit('left',10,c),e=await visit('first',10,b);
  check(d.join('|')===b.join('|')&&e.join('|')===a.join('|'),'Previous and first page order changed.');
  mark('paging 10 + 10 + 4, boundaries, previous and first');
  step('live chart and neighboring bindings');
  const chart=spec.application.views.find(v=>v.charts?.length).charts[0];
  const box=t.locator('[name="'+chart.name+'"]:visible').first();
  await until(async()=>await box.evaluate((n,h)=>n.clientHeight===h,chart.height)&&(await box.innerText()).includes(ticket.marker),'Revised chart height or data did not persist.');
  await view.getByText(a[0],{exact:true}).click();
  await until(async()=>await t.locator('[name="Title Text Box"]:visible').inputValue()===a[0],'Other consumer binding lost.');
  mark('chart renders at declared height and neighboring edit still loads',{height:chart.height});
}).catch(()=>{console.error('Unable to start the register page test.');process.exitCode=1});
