'use strict';
const {check,until,wait}=require('./RuntimeChecks.cjs');

// Derive the control, field, equivalent keyboard route and target together.
// Two different Views can reuse a control name or share a category caption.
function chartRoutes(spec,formName){
 const {forms,views}=spec.application;
 const page=forms.find(f=>f.name===formName);
 check(page,'Missing dashboard Form '+formName);
 const routes=[];
 for(const view of views.filter(v=>page.views.includes(v.name))){
  for(const chart of view.charts||[]){
   const key=view.name+'/'+chart.name;
   const links=(page.connections||[]).filter(r=>r.source===view.name&&r.event==='ChartClick'&&r.chart===chart.name);
   if(!links.length&&chart.informationOnlyReason?.trim())continue;
   check(links.length===1,'No unique chart action for '+key);
   const read=links[0].actions.find(a=>a.method&&(a.fields||a.filterParameter));
   check(read,'Expected a list read for '+key);
   const field=chart.categoryProperty,metric=chart.valueProperty;
   const matches=views.filter(v=>v.type==='list'&&page.views.includes(v.name)&&v.smartObject===view.smartObject&&
     v.defaultListMethod===view.defaultListMethod&&v.properties.includes(field)&&v.properties.includes(metric));
   const alternate=matches.find(v=>read.filterParameter?
      page.commandFlow?.rules.some(r=>r.source===v.name&&r.refresh?.[read.view]===read.filterParameter+'=@'+field):
      page.connections.some(r=>r.source===v.name&&r.event==='ListClick'&&r.actions.some(a=>a.view===read.view&&a.fields?.[field]===field)));
   check(alternate,'Missing keyboard filter for '+key);
   const target=views.find(v=>v.name===read.view);
   check(target&&target.properties.includes(field),'Missing category in target for '+key);
   routes.push({key,source:view.name,control:chart.name,field,metric,summary:alternate.name,target:read.view,
     tracked:links[0].actions.some(a=>a.trackSelection),columns:alternate.properties,
     selectionOnly:(target.selectionOnly||[]).includes(field),
     label:target.propertyLabels?.[field]||field,limit:target.listSettings?.paging?target.listSettings.pageSize:undefined});
  }
 }
 return routes;
}
function named(name){return '[name='+JSON.stringify(name)+']'}
function summaryGrid(t,route){return t.locator('.grid'+named(route.summary))}
function plot(t,route){
 const prefix=route?named(route.source)+' '+named(route.control)+' ':'';
 return t.locator(prefix+'.GenericChartContainer:visible');
}
// Click the actual bar or column aligned with the chosen axis label. Never invoke K2 events from JS.
async function clickCategory(t,value,route){
 const chart=plot(t,route);
 check(await chart.count()===1,'Expected one chart. Supply its source View and control when there are several.');
 const column=async()=>chart.evaluate((host,category)=>{
  const labels=[...host.querySelectorAll('svg text')].filter(n=>n.textContent.trim()===category);
  if(labels.length!==1)return null;
  const label=labels[0].getBoundingClientRect(),x=label.left+label.width/2,y=label.top+label.height/2;
  const bars=[...host.querySelectorAll('g[clip-path] path')].map(n=>n.getBoundingClientRect())
    .filter(r=>r.width>=4&&r.height>=4);
  const matches=bars.filter(r=>(r.left<=x&&x<=r.right&&(r.bottom<=label.top||r.top>=label.bottom))||
     (r.top<=y&&y<=r.bottom&&(r.left>=label.right||r.right<=label.left)));
  if(matches.length!==1)return null;
  const bar=matches[0];
  return {x:bar.left+bar.width*.48,y:bar.top+bar.height*.72};
 },value);
 await until(async()=>!!await column(),'No unique native bar or column for the selected category');
 await chart.scrollIntoViewIfNeeded();await wait(480);
 const point=await column();
 check(point&&point.x>0&&point.y>0,'Native category was not positioned');
 await t.mouse.click(point.x,point.y);await wait(370);
}

// On this K2 build Space dispatches ListClick. Enter selects the row but can dispatch ListDoubleClick.
async function keyboardCategory(t,value,route){
 const menu=t.locator('select[data-chart-filter]:visible, select[data-status-filter]:visible');
 if(await menu.count()){
   const index=await menu.evaluate((el,{v,key})=>Array.from(el.options).findIndex(o=>
     o.dataset.raw===undefined ? o.value===v : o.dataset.group===key&&o.dataset.raw===v),{v:value,key:route?.key});
   check(index>0,'Missing authorized category option');
   await menu.focus();await t.keyboard.press('Alt+ArrowDown');
   await t.keyboard.press('Home');
   for(let n=0;n<index;n++)await t.keyboard.press('ArrowDown');
   await t.keyboard.press('Enter');
   await until(()=>menu.evaluate((el,i)=>el.selectedIndex===i,index),'Filter is unreachable with the keyboard');
   return;
 }
 const cell=t.getByText(value,{exact:true});
 const table=route?summaryGrid(t,route).locator('table.grid-content-table:visible'):
   t.locator('table.grid-content-table:visible').filter({has:cell}).first();
 const header=table.locator('xpath=ancestor::div[contains(concat(" ",normalize-space(@class)," ")," grid ")][1]').locator('table.grid-column-header-table');
 await header.focus();await t.keyboard.press('Tab');
 check(await table.evaluate(node=>node===document.activeElement),'The summary table was skipped in keyboard navigation');
 const rows=table.locator('tr:visible');
 const highlighted=async()=>rows.evaluateAll(nodes=>nodes.findIndex(n=>n.classList.contains('highlighted')));
 const target=await rows.evaluateAll((nodes,key)=>nodes.findIndex(n=>Array.from(n.querySelectorAll('.runtime-list-item')).some(label=>label.textContent.trim()===key)),value);
 check(target>=0,'Missing summary category');
 await until(async()=>await highlighted()>=0,'Keyboard navigation has no current row');
 let index=await highlighted();
 // In a compact SmartBox list K2 can advance a cell before highlighting the next row.
 // Bound by visible cells and fail if focus leaves this table.
 const budget=await table.locator('tr:visible td:visible').count()+await rows.count();
 for(let remaining=budget;remaining>0&&index!==target;remaining--){
   check(await table.evaluate(n=>n===document.activeElement),'Focus left the summary grid.');
   await t.keyboard.press(index<target?'ArrowDown':'ArrowUp');await wait(130);
   index=await highlighted();
 }
 check(index===target,'Keyboard navigation could not reach the category');
 await t.keyboard.press('Space');await wait(350);
}

async function categories(t,route){
 return summaryGrid(t,route).locator('.grid-body tr[aria-rowindex]').evaluateAll((rows,{columns,field,metric})=>rows.map(row=>{
   const item=key=>row.querySelector('td[aria-colindex="'+(columns.indexOf(key)+1)+'"] .runtime-list-item')?.textContent.trim();
   const count=item(metric)||'';
   return {value:item(field),count:Number(count.replace(/,(?=\d{3}(?:,|$))/g,''))};
 }).filter(r=>r.value&&r.count>0),route);
}
async function checkProtected(x,p,preferred){
 const {title,step,mark}=x,t=p.t;
 const routes=chartRoutes(x.spec,x.name);
 check(routes.length>0,'Expected a drillable dashboard');
 for(const route of routes){
  step('native chart to authorized records '+route.field);
  const list=t.locator('.grid'+named(route.target));
  const groups=await categories(t,route);
  const choice=groups.find(g=>g.value===preferred)||groups.sort((a,b)=>a.count-b.count)[0];
  check(choice,'Provide a populated chart to verify '+route.key);
  const {value,count}=choice;
  const menu=t.locator('select[data-chart-filter]:visible, select[data-status-filter]:visible');
  // The SQL probe checks all keys. In the browser compare the complete
  // rendered page between methods, even for a non-displayed filter field.
  const rows=list.locator('tr[aria-rowindex]:visible').filter({has:t.locator('.runtime-list-item')});
  const authorized=groups.reduce((n,g)=>n+g.count,0);
  let clicked;
  for(const method of [clickCategory,keyboardCategory]){
   await p.input('txtFind','Unmatched '+x.run.id);
   await p.click('Find');
   await until(()=>list.getByText('No items to display',{exact:true}).first().isVisible(),'Unable to clear the visible list');
   if(method===keyboardCategory&&!await menu.isVisible())await p.expand(route.summary.slice(x.code.length+1));
   await method(t,value,route);
   await until(async()=>await rows.count()===Math.min(count,route.limit||count),'Unexpected result count for '+route.key);
   const page=await rows.evaluateAll(rs=>JSON.stringify(rs.map(tr=>
     Array.from(tr.querySelectorAll('.runtime-list-item'),e=>e.textContent.trim()))));
   if(method===clickCategory)clicked=page;
   else check(page===clicked,'Keyboard and pointer returned different records for '+route.key);
   if(value===preferred)check(await list.getByText(title,{exact:true}).first().isVisible(),'Expected case missing');
   const values=await list.evaluate((grid,caption)=>{
    const header=Array.from(grid.querySelectorAll('td[role=columnheader]')).find(h=>h.querySelector('.grid-column-header-text')?.textContent.trim()===caption);
    if(!header)return [];
    const index=header.getAttribute('aria-colindex')||header.cellIndex+1;
    return Array.from(grid.querySelectorAll('.grid-body tr[aria-rowindex] td[aria-colindex="'+index+'"] .runtime-list-item')).map(e=>e.textContent.trim());
   },route.label);
   if(!route.selectionOnly)check(values.length===await rows.count(),'Missing category cells for '+route.key);
   check(values.every(v=>v===value),'Unrelated records returned for '+route.key);
   const box=p.field('txtFind');
   check(await box.inputValue()===''||await box.evaluate(n=>n.classList.contains('watermark')),'Stale search');
   if(route.tracked){
    await until(async()=>await p.value('dlbFilterSource')===route.key&&await p.value('dlbFilterValue')===value,'Stale chart state');
    if(await menu.isVisible())await until(()=>menu.evaluate((el,expected)=>{
      const selected=el.selectedOptions[0]?.dataset;
      return selected?.group===expected.key&&selected?.raw===expected.value;
    },{key:route.key,value}),'Picker disagrees with chart');
   }
   await p.refresh();
   await until(async()=>await rows.count()===Math.min(authorized,route.limit||authorized),'Reset did not restore records for '+route.key);
   if(await menu.isVisible())check(await menu.inputValue()==='','Reset left a stale menu selection');
   if(route.tracked)await until(async()=>!(await p.value('dlbFilterSource'))&&!(await p.value('dlbFilterValue')),'Reset left an active chart filter');
   const action=method===clickCategory?'native chart':'keyboard';
   mark(action+' filtered authorized records for '+route.key,{chart:route.key,field:route.field,count});
  }
 }
 await t.evaluate(()=>scrollTo(0,0));
}
module.exports={chartRoutes,plot,categories,clickCategory,keyboardCategory,checkProtected};
