'use strict';
const {check,until,wait}=require('./RuntimeChecks.cjs');

// Click the actual rendered column. Do not invoke K2 events from JavaScript.
async function clickCategory(t,value){
 const chart=t.locator('.GenericChartContainer:visible').first();
 const column=async()=>chart.evaluate((host,category)=>{
  const labels=[...host.querySelectorAll('svg text')].filter(n=>n.textContent.trim()===category);
  if(labels.length!==1)return null;
  const label=labels[0].getBoundingClientRect(),middle=label.x+label.width/2;
  const bars=[...host.querySelectorAll('g[clip-path] path')].map(n=>n.getBoundingClientRect())
    .filter(r=>r.width>=4&&r.height>=8&&r.left<=middle&&middle<=r.right);
  if(!bars.length)return null;
  const bar=bars[0];
  return {x:bar.left+bar.width*.48,y:bar.top+bar.height*.72};
 },value);
 await until(async()=>!!await column(),'No visible native column for the selected category');
 await chart.scrollIntoViewIfNeeded();await wait(480);
 const point=await column();
 check(point&&point.x>0&&point.y>0,'Native category was not positioned');
 await t.mouse.click(point.x,point.y);await wait(370);
}

// On this K2 build Space dispatches ListClick. Enter selects the row but can dispatch ListDoubleClick.
async function keyboardCategory(t,value){
 const menu=t.locator('select[data-status-filter]:visible');
 if(await menu.count()){
   const index=await menu.evaluate((el,v)=>Array.from(el.options).findIndex(o=>o.value===v),value);
   check(index>0,'Missing authorized status option');
   await menu.focus();await t.keyboard.press('Alt+ArrowDown');
   await t.keyboard.press('Home');
   for(let n=0;n<index;n++)await t.keyboard.press('ArrowDown');
   await t.keyboard.press('Enter');
   await until(async()=>await menu.inputValue()===value,'Status picker not reachable with keyboard');
   return;
 }
 const cell=t.getByText(value,{exact:true});
 const table=t.locator('table.grid-content-table:visible').filter({has:cell}).first();
 const header=table.locator('xpath=ancestor::div[contains(concat(" ",normalize-space(@class)," ")," grid ")][1]').locator('table.grid-column-header-table');
 await header.focus();await t.keyboard.press('Tab');
 check(await table.evaluate(node=>node===document.activeElement),'The summary table was skipped in keyboard navigation');
 const rows=table.locator('tr:visible');
 const highlighted=async()=>rows.evaluateAll(nodes=>nodes.findIndex(n=>n.classList.contains('highlighted')));
 const target=await rows.evaluateAll((nodes,key)=>nodes.findIndex(n=>Array.from(n.querySelectorAll('.runtime-list-item')).some(label=>label.textContent.trim()===key)),value);
 check(target>=0,'Missing summary category');
 await until(async()=>await highlighted()>=0,'Keyboard navigation has no current row');
 let index=await highlighted();
 for(let remaining=await rows.count();remaining>0&&index!==target;remaining--){
   await t.keyboard.press(index<target?'ArrowDown':'ArrowUp');await wait(130);
   index=await highlighted();
 }
 check(index===target,'Keyboard navigation could not reach the category');
 await t.keyboard.press('Space');await wait(350);
}

async function checkProtected(x,p,status){
 const {title,step,mark}=x;
 step('native chart to authorized records');
 const list=p.t.locator('.view').filter({has:p.t.getByText('Open a record',{exact:true})}).last();
 for(const method of [clickCategory,keyboardCategory]){
   await p.input('txtFind','Unmatched '+x.run.id);
   await p.click('Find');await until(()=>list.getByText('No items to display',{exact:true}).first().isVisible(),'Unable to clear the visible list');
   if(method===keyboardCategory&&!await p.t.locator('select[data-status-filter]').isVisible())await p.expand('Summary');
   await method(p.t,status);
   await until(async()=>await list.getByText(title,{exact:true}).first().isVisible()&&
     await list.locator('tr:visible').filter({has:p.t.getByText(status,{exact:true})}).count()===1&&
     !await list.getByText('Rejected',{exact:true}).first().isVisible()&&
     !await list.getByText('Draft',{exact:true}).first().isVisible(),'Unexpected visible rows after selection');
   const box=p.field('txtFind');
   check(await box.inputValue()===''||await box.evaluate(n=>n.classList.contains('watermark')),'Stale term after category selection');
   await p.refresh();
   mark(method===clickCategory?'native chart cleared search and selected authorized status':'keyboard status filter reached the same authorized rows');
 }
 await p.t.evaluate(()=>scrollTo(0,0));
}
module.exports={clickCategory,keyboardCategory,checkProtected};
