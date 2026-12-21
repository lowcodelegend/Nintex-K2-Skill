'use strict';
const {check,until,wait}=require('./RuntimeChecks.cjs');

// Exercise switching a single Form between records with and without children.
async function authorDrafts(x){
 const {brief,owner,home,step,mark}=x;
 if(!brief.exampleCase)return;
 step('additional draft investigations');
 for(const draft of brief.exampleCase.drafts){
  const p=await home(owner);
  await p.click('New');
  await p.field('txtSubject').waitFor();
  await p.input('txtSubject',draft.subject);
  await p.input('txtDepartment',draft.department);
  await p.input('txtDetails',draft.description);
  await p.click('Save');
  await p.equals('lblStatus','Draft');
  await p.equals('lblMessage','Draft saved.');
  await p.t.close();
 }
 mark('additional owner drafts saved without dispatch',{count:brief.exampleCase.drafts.length});
}

async function switchCases(x,p){
 const {brief,peer,home,step,mark,filename}=x;
 if(!brief.exampleCase)return;
 step('switch between investigations on one Form');
 const drafts=brief.exampleCase.drafts;
 const restricted=await home(peer);
 check(!await restricted.has('Draft'),'Unassigned draft count leaked.');
 for(const draft of drafts){
  await p.seen(draft.subject);
  check(!await restricted.has(draft.subject),'Unassigned draft visible.');
 }
 await restricted.t.close();
 const flag=async()=>await p.value('dlbLoadedFiles');
 const openFiles=async(expected)=>{
  check(await flag()==='','Switching the master kept a stale child marker.');
  await p.tab('Documents');
  await until(async()=>await flag()==='current','Child data never loaded.');
  await wait(340);
  const count=await p.t.locator('span.runtime-list-item:visible').filter({hasText:filename}).count();
  check(count===expected,'Documents from the wrong case.');
 };
 await p.open();
 await openFiles(1);
 if(x.spec.application.styleProfile){
  const link=p.t.getByRole('button',{name:'Download '+filename,exact:true});
  await link.waitFor();
  await require('./RecordDownload.cjs').verifyDownload(p.t,link,x.folder,filename,x.revised,true);
  await p.click('ClearFile');
  mark('inline authorized file download matched latest bytes');
 }
 await p.select(filename);
 await until(async()=>await p.field('btnFetch').isVisible(),'Document key not selected.');
 await p.click('Fetch');
 await p.equals('lblFileMessage',filename+' · version 2 is ready.');
 await p.download('filDownload',x.revised,filename);
 await p.tab('Home');
 await p.open(drafts[0].subject);
 await p.equals('lblStatus','Draft');
 check(await p.field('txtDepartment').inputValue()===drafts[0].department,'Wrong draft.');
 await openFiles(0);
 if(x.spec.application.styleProfile){
  const original=p.t.viewportSize();
  for(const width of [375,1366]){
   await p.t.setViewportSize({width,height:850});await wait(520);
   const layout=await p.field('btnAttach').evaluate(el=>{
    const row=el.closest('.row'),box=el.closest('.root-table').getBoundingClientRect();
    return {width:innerWidth,height:Math.round(box.height),joined:!!row.nextElementSibling?.querySelector('.grid')&&getComputedStyle(el.closest('.innerpanel')).marginBottom==='0px',
      fit:box.right<=innerWidth+1&&box.left>=-1};
   });
   check(layout.fit&&layout.joined&&layout.height<(width===375?430:300),'Document toolbar clipped, detached or oversized '+JSON.stringify(layout));
   mark('compact document actions at '+width,layout);
  }
  if(original)await p.t.setViewportSize(original);
 }
 check(!await p.field('btnFetch').isVisible()&&!await p.value('lblFileMessage')&&
       !await p.field('filDownload').isVisible()&&!await p.has(filename),'Stale file selection, message or download.');
 await p.tab('Home');
 await p.open();
 await openFiles(1);
 await p.tab('Home');
 await p.t.evaluate(()=>scrollTo(0,0));
 mark('authorized drafts and master switch cleared old files and selection',{drafts:drafts.length,visible:[1,0,1],peer:0,downloaded:2,selectionCleared:true});
}
module.exports={authorDrafts,switchCases};
