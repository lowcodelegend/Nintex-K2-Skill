'use strict';
const path=require('node:path');
const {journey,check,until,wait,json}=require('./RuntimeChecks.cjs');
const {list,has}=require('./RegisterList.cjs');
const {fit}=require('./WorkspaceChecks.cjs');

journey(async x=>{
 const {dir,contract,as,step,spec,code,folder,mark}=x;
 const app=spec.application;
 check(contract.kind==='register'&&!app.styleProfile,'Native register inspection only.');
 const created=json(path.join(folder,'test.json')).passed.find(e=>e.event==='two records and live Query chart');
 check(created?.one,'Run the creation test first.');
 const owner=await as('owner'),peer=await as('peer');
 const view=app.views.find(v=>v.name===code+'.Record List');
 const focused=app.forms.find(f=>f.name===code+'.Home').viewSettings[view.name].collapsible;
 const title=contract.samples.saved;
 step('native layout and chart');
 const t=await owner.open(code+'.Home');
 const grid=list(t);
 await until(()=>has(grid,title),'Expected an existing test item.');
 const main=t.locator('.GenericChartContainer').first();
 await until(async()=>((await main.innerText())||'').includes(contract.samples.group),'Expected grouped results.');
 check(!await t.locator('[name="tblDebug"]:visible,[data-k2-workspace]').count(),'Unexpected public debug layout or style.');
 check(await grid.locator('.grid-paging-control:visible').count()===1&&
  Boolean(await grid.locator('.filterContainer:visible').count())===view.listSettings.filtering,'List chrome differs from the manifest.');
 for(const width of [1366,768,375]){
  const detail=await fit(t,width,false,true);
  if(width!==768)await t.screenshot({path:path.join(folder,'native-register-'+width+'.png'),scale:'css'});
  mark('native register at '+width+'px',detail);
 }
 step('selected record and collapse state');
 const alt=await peer.open(code+'.Home');
 const record=list(alt);
 await until(()=>has(record,title),'Expected a shared item in the second session.');
 await record.getByText(title,{exact:true}).first().click();
 const input=k=>alt.locator('input[name="'+k+' Text Box"]:visible').first();
 await until(async()=>await input('RecordId').inputValue()===String(created.one),'Incorrect shared key');
 await wait(320);
 check(await input('Title').inputValue()===title&&await has(record,title)===!focused,'Unexpected focused panel state.');
 mark('peer opened exact saved key with configured panels',{focused});
}).catch(()=>{console.error('Cannot inspect the native register.');process.exitCode=1});
