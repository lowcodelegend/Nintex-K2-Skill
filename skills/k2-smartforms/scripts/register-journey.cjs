'use strict';
const {journey,check,until,wait,json}=require('./RuntimeChecks.cjs');
const path=require('node:path');
journey(async({dir,spec,code,contract,as,mark,step,folder})=>{
  const brief=json(path.join(dir,'brief.json'));
  check(brief.syntheticSharedEdits===true&&contract.kind==='register'&&brief.reportGroup,'Use only a synthetic grouped register.');
  const editor=spec.application.views.find(v=>v.recordEditorKey);
  const fields=editor.properties.slice(1),group=brief.reportGroup;
  check(fields.includes(group)&&group!=='Title','Expected a separate grouping field.');
  const owner=await as('owner'),peer=await as('peer');
  const name=code+'.Home';
  const page=await owner.open(name);
  const button=text=>page.getByText(text,{exact:true}).filter({visible:true}).last();
  const field=key=>page.locator('[name="'+key+' Text Box"]:visible');
  const samples=contract.samples,{newItem:first,second,saved:renamed}=samples;
  const {list,has,search,navigate}=require('./RegisterList.cjs');
  const main=spec.application.views.find(v=>v.name===code+'.Record List');
  const admin=spec.application.views.find(v=>v.name===code+'.Saved searches');
  const records=list(page),chart=page.locator('.GenericChartContainer').first();
  const focus=spec.application.forms[0].viewSettings[main.name].collapsible;
  const items=async(...names)=>{for(const n of names)await until(()=>has(records,n),'Missing list entry '+n)};
  const view=async value=>until(async()=>((await chart.textContent())||'').includes(value),'Stale chart after changes');
  const click=async text=>{await button(text).click();await wait(300)};
  const input=async(key,value)=>{await field(key).fill(value);await field(key).blur()};
  const create=async(title,category,number)=>{
    for(const key of fields)await input(key,key==='Title'?title:key===group?category:samples.fields.find(f=>f.name===key)[number===1?'one':'two']);
    await click('Create');await items(title);await view(category);
    await until(()=>button('Save').isVisible(),'Create did not enter edit mode');
    const id=await field(editor.recordEditorKey).inputValue();
    check(/^[1-9]\d*$/.test(id),'Missing created key');return Number(id);
  };
  step('empty state and required fields');
  await until(()=>has(records,'No items to display'),'Refusing to modify a nonempty register');
  check(await button('Create').isVisible()&&!await button('Delete').isVisible(),'Wrong empty state');
  await click('Create');
  check(await page.locator('.invalid,[aria-invalid=true]').count()>=editor.requiredProperties.length &&
        await has(records,'No items to display'),'Required fields missed');
  mark('empty state and blank save rejected');
  step('create records');
  const one=await create(first,samples.from,1);await click('New record');
  check(!(await field('RecordId').inputValue()),'Stale selection');
  const two=await create(second,samples.other,2);
  check(one!==two,'Duplicate key');await view(samples.from);
  mark('two records and live Query chart',{one,two});
  step('group and list drill-through');
  await require('./ChartSelection.cjs').keyboardCategory(page,samples.from);
  await until(async()=>await has(records,first)&&!await has(records,second),'Group did not filter the linked list.');
  mark('keyboard summary reached the selected group');
  await records.getByText(first,{exact:true}).click();
  await until(async()=>await field('RecordId').inputValue()===String(one),'Wrong selected key.');
  if(focus){
    await until(async()=>!await has(records,first)&&await field('Title').isVisible(),'Focused edit did not swap panels');
    mark('selected row loaded before focused edit');
  }
  await input('Title',renamed);await input(group,samples.group);await click('Save');await view(samples.group);
  await until(async()=>!(await chart.textContent()).includes(samples.from),'Old group survived');
  await items(renamed,second);
  mark('group to record to edit with chart refresh');
  step('quick search and sort');
  await search(page,records,main,samples,renamed,second,mark);
  step('chart category drill-through');
  if(main.listSearch){
   const input=records.locator('input[name^="Search property "]:visible');
   await input.fill('No matches');await input.blur();await button('Find').click();
   await until(()=>has(records,'No items to display'),'No empty search before selecting chart');
  }
  await require('./ChartSelection.cjs').clickCategory(page,samples.group);
  await until(async()=>await has(records,renamed)&&!await has(records,second),'Native chart did not narrow to a single group.');
  if(main.listSearch){
   const input=records.locator('input[name^="Search property "]:visible');
   check(await input.inputValue()===''||await input.evaluate(n=>n.classList.contains('watermark')),'Selected chart left a stale term');
  }
  mark('native chart category to selected rows');
  await page.reload({waitUntil:'domcontentloaded'});await items(renamed,second);
  const header=records.locator('.grid-column-header-text[title="Title"]');
  await header.click();await wait(420);
  const firstRow=async()=>records.getByText(renamed,{exact:true}).or(records.getByText(second,{exact:true})).first().innerText();
  await until(async()=>await firstRow()===second,'Ascending sort failed');await header.click();await until(async()=>await firstRow()===renamed,'Descending sort failed');
  mark('two sort directions');
  if(admin||main.listSettings.filtering){
  if(admin){
    await navigate(page,owner,'Saved filters',code+'.Filters');
    await items(renamed,second);
    await search(page,records,admin,samples,renamed,second,mark);
  }
  step('save a personal filter');
  const configure=async t=>{await list(t).getByText('Configure a new filter',{exact:true}).locator('../..').click();await t.locator('#addFilterName').waitFor()};
  const ok=async()=>{await page.locator('.popup:visible a:visible').getByText('OK',{exact:true}).last().click();await wait(500)};
  const filter=code+' personal filter';
  await configure(page);
  await page.locator('#addFilterName').click();await page.locator('#FilterName').fill(filter);
  await page.locator('#addButton_FilterWidget').click();
  await page.locator('.popup:visible tr:visible').filter({hasText:'RecordId'}).last().locator('a.dropdown').first().click();
  await page.getByText(group,{exact:true}).last().click();
  await page.locator('.popup:visible .token-input-editor-area:visible').last().fill(samples.group);await page.keyboard.press('Tab');await wait(250);
  step('save filter detail');await ok();step('refresh filter list');await page.locator('.popup:visible').getByText(filter,{exact:true}).filter({visible:true}).first().waitFor();step('commit filter list');await ok();
  step('reload saved filter');await page.reload();await items(renamed,second);step('choose personal filter');
  const selector=records.locator('a.input-control:visible').filter({hasText:'Default'}).first();
  await page.bringToFront();await selector.scrollIntoViewIfNeeded();await wait(500);await selector.click();await wait(320);
  step('apply saved filter');
  const option=page.getByText(filter,{exact:true}).filter({visible:true}).last();
  if(!await option.isVisible()&&await selector.getAttribute('aria-expanded')==='false')await selector.click();
  await option.click();
  await until(async()=>await has(records,renamed)&&!await has(records,second),'Saved filter did not persist');
  step('separate identity');
  const p=await peer.open(admin?code+'.Filters':name);
  await until(()=>has(list(p),renamed),'Peer could not read shared records');
  await configure(p);
  check(!await has(p.locator('.popup:visible'),filter),'Saved filter leaked to peer');
  await p.close();mark('personal saved filter and second-user isolation');
  step('remove filter and check cancellation');
  await configure(page);await page.locator('.popup:visible').getByText(filter,{exact:true}).last().click();
  await page.locator('#removeFilterName').click();await click('Yes');await ok();await items(renamed,second);
  if(admin){await navigate(page,owner,'Home',name);await items(renamed,second)}
  }
  await records.getByText(second,{exact:true}).click();await until(async()=>await field('RecordId').inputValue()===String(two),'Wrong row before removal');
  await click('Delete');await click('Cancel');
  check(await field('Title').inputValue()===second&&await button('Delete').isVisible(),'Cancel changed the selected item');
  await click('Delete');await click('Confirm delete');
  await until(async()=>!await has(records,second)&&!(await chart.textContent()).includes(samples.other),'Delete did not refresh dashboard');
  await page.reload();await items(renamed);await view(samples.group);
  check(!await has(records,second),'Removed item returned');
  mark('cancel, confirmed delete and reopen');
  step('debug inheritance');
  const debug=await owner.open(name,{showDebugTables:'true'});
  const tables=t=>t.locator('[name="tblDebug"]:visible');
  const expected=spec.application.forms[0].views.length+1;
  check(await tables(page).count()===0&&await tables(debug).count()===expected,'Incorrect debug inheritance');
  await debug.close();mark('debug propagation',{expected});
  step('narrow screen');
  await page.setViewportSize({width:375,height:812});await wait(550);
  if(main.listSearch){
    const box=records.locator('input[name^="Search property "]:visible');
    await box.scrollIntoViewIfNeeded();
    const ok=await records.locator('input[name^="Search property "]:visible,a[name^="List "]:visible').evaluateAll(els=>
      els.length>=3&&els.every(e=>{const r=e.getBoundingClientRect();return r.left>=0&&r.width>=24&&r.right<=innerWidth+2}));
    check(ok,'Search tools outside the narrow viewport');
    await page.screenshot({path:path.join(folder,'register-search.png')});
  }
  await field('Title').scrollIntoViewIfNeeded();
  const fits=await field('Title').evaluate(n=>n.getBoundingClientRect().width>80&&n.getBoundingClientRect().right<=innerWidth+2);
  check(fits,'Title outside narrow viewport');
  await page.screenshot({path:path.join(folder,'register-mobile.png')});
  mark('narrow-screen input and screenshot');
}).catch(()=>{console.error('Unable to start the synthetic register test.');process.exitCode=1});
