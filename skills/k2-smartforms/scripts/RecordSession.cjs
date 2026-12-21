'use strict';
const path=require('node:path');
const {wait,until,check,json}=require('./RuntimeChecks.cjs');

async function fixture(state){
 const {dir,code,contract,as,mark,step,folder}=state;
 const run=json(path.join(folder,'scenario.json')),brief=json(path.join(dir,'brief.json'));
 const expense=contract.kind==='expense';
 check((expense||contract.kind==='investigation') && brief.synthetic===true && run.code===code &&
       /^[0-9a-f]{8}$/.test(run.id) && contract.kind===brief.pattern,'Use a generated isolated trial.');
 const owner=await as('owner'),peer=await as('peer');
 const stages=Object.fromEntries(contract.stages.map(s=>[s.key,s.caption]));
 const sample=contract.stageSamples||{template:'Request records',visit:'Site visit',independent:'Specialist opinion'};
 const name=code+'.Home',tabName=expense?'Claim':'Case';
 const title=brief.exampleCase?.subject||code+' '+run.id+' '+(expense?'Site visit':'Incident report');
 function panel(t){
   const txt=s=>t.getByText(s,{exact:true}).filter({visible:true}).first();
   const field=(key,visible=true)=>t.locator('[name="'+key+'"]'+(visible?':visible':'')).first();
   const has=async s=>txt(s).isVisible();
   const value=async k=>(await field(k,false).textContent({timeout:5500})||'').trim();
   const equals=(k,v)=>until(async()=>await value(k)===v,'Wrong '+k);
   const seen=(s)=>until(()=>has(s),'Expected content not visible.');
   const tab=async s=>{
     const item=t.locator('.tab-text:visible').filter({hasText:new RegExp('^'+s+'$')});
     const link=await item.isVisible()?item:t.getByText(s,{exact:true}).filter({visible:true}).first();
     try{await link.click({timeout:20000})}
     catch(error){
       if(error.name!=='TimeoutError')throw error;
       const popup=await t.locator('.popup:visible').count();
       const blocked=await t.locator('.ajaxLoader:visible,.modalizer:visible,.overlay:visible').count();
       throw Error('Tab timeout '+s+' (dialogs '+popup+', overlays '+blocked+'). Verify the current screen before proceeding.');
     }
     await wait(160);
   };
   const input=async(k,v)=>{const x=field(k);await x.fill(String(v));await x.blur()};
   const select=async s=>{
     await t.locator('span.runtime-list-item:visible').filter({hasText:new RegExp('^'+s.replace(/[.*+?^$()+|[\]\\{}]/g,'\\$&')+'$')}).first().click();await wait(360)};
   const click=async id=>{
     const target=field('btn'+id);
     await target.click();
     await wait(350);
   };
   const error=async(id,match)=>{
     await click(id);
     await until(()=>has('OK'),'Expected a business rejection for '+id);
     const message=await t.locator('body').innerText();
     check(match.test(message),'Unexpected rejection on '+id);
     await txt('OK').click();
     await until(async()=>!await has('OK'),'Dismiss the business error.');
   };
   const reload=async()=>{await t.reload({waitUntil:'domcontentloaded'});await ready()};
   const ready=async()=>{
     await field('btnRefresh').waitFor({state:'visible',timeout:15500});
     await until(async()=>/Submitter|Reviewer|Manager|Finance/.test(await value('lblSession')),'No signed-in project roles.');
     await wait(380);
   };
   const refresh=async()=>{await tab('Home');await click('Refresh');await wait(900)};
   const expand=async suffix=>{
     const plus=t.locator('.row:has([name$=".'+suffix+'"]) a.expand-vertical:visible').first();
     if(await plus.isVisible()){await plus.click();await wait(400)}
   };
   const open=async(record=title)=>{
     await seen(record);await select(record);
     await until(async()=>await field('txtSubject').isVisible()?await field('txtSubject').inputValue()===record:await field('lblSubject').isVisible()&&await value('lblSubject')===record,'Incorrect parent passed to editor.');
     await wait(320);
   };
   const current=async expected=>{
     await tab(tabName);
     if(await value('lblStatus')!==expected){
       await click('Reload');await wait(750);
     }
     if(await value('lblStatus')!==expected){
       await refresh();await open();
     }
     await equals('lblStatus',expected);
   };
   const stage=async (label,expect)=>{
     const row=t.locator('tr:visible').filter({has:t.getByText(label,{exact:true})}).last();
     await until(async()=>await row.count()===1&&(await row.innerText()).includes(expect),'Wrong state for '+label);
   };
   const attach=async(name,bytes,id='Attach',type='Evidence')=>{
     if(id==='Attach')await input('txtFileType',type);
     const key=(await field('filUpload').getAttribute('id')).replace(/_FilePanel$/,'');
     await t.locator('[id="'+key+'_file-inputId"]').setInputFiles({name,mimeType:'text/plain',buffer:Buffer.from(bytes)});
     await until(async()=> (await field('filUpload').innerText()).includes(name)&&await field('filUpload').evaluate(e=>e.classList.contains('uploaded')),'K2 did not stage the file.');
     await wait(280);await click(id);
   };
   const download=async(k,bytes,name)=>{
     const control=field(k);
     await until(async()=>await control.isVisible() && (await control.innerText()).includes(name),'File control has no result.');
     return await require('./RecordDownload.cjs').verifyDownload(t,control,folder,name,bytes);
   };
   return {t,txt,field,expand,value,equals,has,seen,tab,input,select,click,error,reload,ready,refresh,open,current,stage,attach,download};
 }
 const home=async person=>{
   const p=panel(await person.open(name));
   await p.ready();return p;
 };
 const tasks=async(person,expected=1)=>{
   const list=await home(person);
   await list.tab('Tasks');
   const rows=list.t.locator('.WorklistItemGridRow:visible').filter({hasText:code+'.Route work'});
   await until(async()=>await rows.count()===expected,'Unexpected number of project tasks.',18000);
   check(await list.t.locator('.WorklistItemGridRow:visible').count()===expected,'Unrelated process in application worklist.');
   return {list,rows};
 };
 const openTask=async(person,stageName)=>{
   const {list,rows}=await tasks(person);
   const page=await person.task(list.t,()=>rows.locator('.WorklistItemFirstCell span').first().click());
   const work=panel(page);
   await work.equals('outStage',stageName);
   check(await work.value('outSubject')===title,'Wrong task business record.');
   check(!await page.locator('#WorkflowStrip:visible').count(),'Unexpected second workflow action strip.');
   await list.t.close();return work;
 };
 const decide=async(task,id,note='Checked supporting information')=>{
   step('decision '+id+' on the open task');
   check(await task.field('txtDecision').isEditable(),'Task changed. Check sign-in and current task authority.');
   await task.input('txtDecision',note);
   step('submitted '+id+' decision, verify outcome before retrying');
   await task.click(id);
   await until(async()=>await task.value('outNotice')==='Action sent to K2.','K2 action did not return.');
   check(!await task.field('btnConfirm').isVisible(),'Confirm remained visible after action.');
   await task.t.close();
 };
 const confirmOnly=async(person)=>{
   const {list,rows}=await tasks(person);
   await rows.locator('.WorklistTableSelectGridArrow').click();
   await list.t.locator('.worklist-action-text:visible').filter({hasText:/^Confirm$/}).click();
   await wait(1300);await list.t.close();
 };
 const filename='Note-'+run.id+'.txt',original='Receipt '+run.id+'\n',revised='Revised receipt '+run.id+'\n';
 const managed=async()=>{const h=await home(owner);await h.open();return h};
 const reviewFile=async task=>{
   check(!await task.field('btnReadFile').isVisible(),'Download offered before selection');
   await task.select(filename);await task.equals('selFile',filename);await task.click('ReadFile');
   await task.download('filReviewDownload',revised,filename);
   check(await task.value('outStage')!=='' && await task.field('txtDecision').isEnabled(),'Reading the attachment lost task context.');
 };
 return {...state,run,brief,expense,stages,sample,name,tabName,title,owner,peer,panel,home,tasks,openTask,decide,confirmOnly,filename,original,revised,managed,reviewFile};
}
module.exports={fixture};
