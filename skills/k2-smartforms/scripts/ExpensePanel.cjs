'use strict';
const path=require('node:path');
const {json,check,until,wait}=require('./RuntimeChecks.cjs');
const {verifyDownload}=require('./RecordDownload.cjs');
function panel(t){
  const field=name=>t.locator('[name="'+name+'"]:visible').first();
  const txt=text=>t.getByText(text,{exact:true}).filter({visible:true}).first();
  const seen=async text=>until(()=>txt(text).isVisible(),'Missing expected content on the current page.');
  const value=async key=>(await field(key).innerText()).trim();
  const input=async(k,v)=>{await field(k).fill(String(v));await field(k).blur()};
  const click=async k=>{await field('btn'+k).click();await wait(280)};
  const tab=async key=>{
    await t.locator('.tab-text:visible').filter({hasText:new RegExp('^'+key+'$')}).click({timeout:18000});await wait(180);
  };
  const select=async s=>{await txt(s).click();await wait(360)};
  const denied=async(id,reason)=>{
    await click(id);await seen('OK');await seen(reason);
    await txt('OK').click();await until(async()=>!await txt('OK').isVisible(),'Close the validation message.');
  };
  const attach=async file=>{
    const receipt=field('filReceipt');
    const key=(await receipt.getAttribute('id')).replace(/_FilePanel$/,'');
    await t.locator('[id="'+key+'_file-inputId"]').setInputFiles({name:file.name,mimeType:'text/plain',buffer:Buffer.from(file.body)});
    await until(async()=>(await receipt.innerText()).includes(file.name)&&
      await receipt.evaluate(e=>e.classList.contains('uploaded')),'Receipt staging failed.');
    await wait(240);
  };
  const setCategory=async name=>{
    const host=field('ddlCategory host');
    if((await host.innerText()).trim().split(/\r?\n/).at(-1).trim()!==name){
      await host.locator('a.dropdown').click();
      await t.getByText(name,{exact:true}).filter({visible:true}).last().click();
      await until(async()=>(await host.innerText()).trim().split(/\r?\n/).at(-1).trim()===name,'Check category choice.');
    }
  };
  return {t,field,txt,seen,value,input,click,tab,select,denied,attach,setCategory};
}
async function fixture(state){
 const {dir,code,contract,as,mark,step,folder}=state;
 const brief=json(path.join(dir,'brief.json')),matrix=contract.matrix;
 check(contract.kind==='smartbox-expenses'&&brief.synthetic===true&&brief.shortCode===code,'Expected a native pilot.');
 const owner=await as('owner'),peer=await as('peer');
 const home=async(user=owner)=>panel(await user.open(code+(user===owner?'.Home':'.Desk')));
 const work=async(stage,purpose)=>{
   const user=stage==='Correction'?owner:peer;
   const p=await home(user);
   await p.tab('Tasks');
   const rows=p.t.locator('.WorklistItemGridRow:visible');
   // Refresh only the app worklist. Each task action below runs at most once.
   for(let i=0;i<8;i++){
     if(await rows.filter({hasText:purpose}).count())break;
     await wait(850);
     if(!await rows.filter({hasText:purpose}).count()){
       const refresh=p.t.locator('.RefreshInput:visible').first();
       if(await refresh.isVisible())await refresh.click();
     }
   }
   check(await rows.count()===1&&await rows.filter({hasText:purpose}).count()===1&&
         await rows.filter({hasText:code+'.Review expenses'}).count()===1,'Expected one current app task for '+stage);
   const t=await user.task(p.t,()=>rows.locator('.WorklistItemFirstCell span').first().click(),stage);
   const w=panel(t);
   await until(async()=>await w.value('outStage')===stage&&await w.value('outPurpose')===purpose,'Task does not match the intended trip and stage.');
   check(!await t.locator('#WorkflowStrip:visible').count(),'Unexpected second action strip.');
   if(stage!=='Correction'){
     const due=await w.value('outDue');
     check(/^\d{4}-\d\d-\d\d$/.test(due),'Missing working-day due date.');
     mark('review due',{stage,purpose,due});
   }
   await p.t.close();return w;
 };
 const decide=async(w,stage,action,claim,note='')=>{
   step(claim+' '+stage+' '+action);
   if(action==='Query')await w.input('txtQuestion',note);
   if(action==='Respond')await w.input('txtReply',note);
   await w.click(action);
   await until(async()=>await w.value('lblDecision')==='Sent to K2. You can close this task.','Check the recorded task before retrying.');
   check(!await w.field('btn'+action).isVisible(),'Decision remained active.');
   mark('task completed',{stage,action,claim});
   await w.t.close();
 };
 const download=async(w,key,file)=>{
   const f=w.field(key);
   await until(async()=>await f.isVisible()&&(await f.innerText()).includes(file.name),'Missing receipt on the selected line.');
   return await verifyDownload(w.t,f,folder,file.name,file.body);
 };
 return {...state,brief,matrix,owner,peer,home,work,decide,download,panel};
}
module.exports={panel,fixture};
