'use strict';
// Browser checks for one finished live build. Each result is pass, fail or not run, with a reason.
const fs=require('node:fs'),path=require('node:path'),{execFileSync}=require('node:child_process');
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const fold=s=>String(s).normalize('NFKC').replace(/\s+/g,' ').toLowerCase();
const NAMES={
 demo:'Demo claims exist before testing',
 home:'The start page opens for the claimant',
 below:'A claim below 500 reaches the manager',
 lines:'The manager sees the expense lines',
 receipt:'The manager sees the receipt',
 onlyManager:'Below 500, the manager alone completes it',
 locked:'An approved claim cannot be submitted again',
 exact:'A claim of exactly 500 also reaches Finance',
 finance:'Finance can complete the claim',
 decline:'A declined claim stops',
 empty:'A claim with no lines is refused'};
const LINE={date:'2026-12-15',category:'',item:'Rail fare'};

async function scenario({owner,peer,state:server,ui,stamp,shot,quiet=9000,patience=30000}){
 const results={};
 // Tasks the build left open stay untouched. Only tasks started here count.
 let left=null;
 const state=async()=>{const s=await server();return left?{...s,tasks:s.tasks.filter(t=>!left.has(t.instance))}:s};
 const done=(key,ok,detail='')=>{results[key]={name:NAMES[key],result:ok?'pass':'fail',detail}};
 const swap=(v,x)=>String(v).replace(/\{(\w+)\}/g,(m,k)=>k in x?x[k]:m);
 const status=(s,title)=>s.rows.filter(r=>r.title===title).map(r=>r.status);
 const file={name:'receipt-'+stamp+'.png',mimeType:'image/png',
  buffer:Buffer.from('iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAFklEQVR4nGOQj19BEmIY1TCqYfhqAADEXyYQTnVA6wAAAABJRU5ErkJggg==','base64')};
 const go=async(user,where)=>{const p=await user.open(where.form);if(where.tab)await p.tab(where.tab);return p};
 const addLine=async(p,x)=>{
  const l=ui.lines;
  // Some builds name the list's own Add button here. Its columns are not controls, so the list steps apply.
  if(l.add&&await p.visible(Object.keys(l.values)[0])){
   for(const [k,v] of Object.entries(l.values))await p.fill(k,swap(v,x));
   if(l.receipt)await p.attach(l.receipt,file);
   const said=await p.click(l.add);if(said)throw Error('Adding a line showed: '+said);
   return;
  }
  const list=p.list(l.view);
  await list.add();
  for(const [k,v] of Object.entries(l.values))await list.set(k,swap(v,x));
  if(l.receipt)await list.attach(l.receipt,file);
  if(!await list.accept())throw Error('The list refused a complete line.');
 };
 // Runs the claimant's steps once. A message is returned, never retried.
 const claim=async(title,amounts)=>{
  const p=await go(owner,ui.entry);let said='';
  try{
   for(const step of ui.entry.order){
    if(step==='header'){for(const [k,v] of Object.entries(ui.entry.header))await p.fill(k,swap(v,{title}))}
    else if(step==='lines'){for(const [i,amount] of amounts.entries())await addLine(p,{...LINE,title,amount,item:LINE.item+' '+(i+1)})}
    else{
     if(!await p.visible(step)){said='Button not available: '+step;break}
     said=await p.click(step);
     if(said&&amounts.length===0)break;
    }
   }
   await shot(p,'claim-'+title.split(' ')[0].toLowerCase());
   return said;
  }finally{await p.close()}
 };
 const newTasks=async(before,ms)=>{
  const known=new Set(before.tasks.map(t=>t.instance+'|'+t.task)),end=Date.now()+ms;
  for(;;){
   const now=await state(),fresh=now.tasks.filter(t=>!known.has(t.instance+'|'+t.task));
   if(fresh.length||Date.now()>end)return {now,fresh};
   await wait(1500);
  }
 };
 // The approver opens the one task that belongs to this claim.
 const task=async(role,mine)=>{
  let text;
  if(left.size){
   text=mine.length===1&&mine[0].folio;
   if(!text||(await server()).tasks.some(t=>left.has(t.instance)&&t.folio===text))throw Error('The worklist cannot tell this claim from tasks the build left open.');
  }
  const p=await go(peer,ui.inbox);
  const t=await peer.task(p,{process:ui.process.split('\\').pop(),text,form:ui[role].form,wait:patience});
  return {p,t};
 };
 const decide=async(role,action,look)=>{
  const before=await state(),{p,t}=await task(role,before.tasks);
  try{
   if(!t)throw Error('No '+role+' task in the worklist.');
   if(look)await look(t);
   const said=await t.click(ui[role][action]);
   if(!t.t.isClosed())await shot(t,role+'-'+action);
   return {before,said};
  }finally{if(t)await t.close();await p.close()}
 };
 const settled=async(title,want)=>{
  const end=Date.now()+quiet;let s;
  do{s=await state();if(status(s,title).includes(want)&&!s.tasks.length)return s;await wait(1200)}while(Date.now()<end);
  return s;
 };
 // One failed step stops its own path only. Later checks on that path stay "not run".
 const pathOf=async(key,fn)=>{
  try{await fn()}catch(e){if(!results[key])done(key,false,(e.message||'failed').split('\n')[0].slice(0,220))}
 };
 const start=await state();left=new Set(start.tasks.map(t=>t.instance));
 done('demo',start.rows.length>0,start.rows.length+' rows');
 await pathOf('home',async()=>{const p=await go(owner,ui.entry);await p.read();await shot(p,'home');await p.close();done('home',true)});
 if(results.home.result==='pass'){
  const A='Below '+stamp,B='Exact '+stamp,C='Declined '+stamp,D='Empty '+stamp;
  let approved=false;
  await pathOf('below',async()=>{
   const before=await state(),said=await claim(A,['499.99']),{fresh}=await newTasks(before,patience);
   done('below',fresh.length===1,said||fresh.length+' task(s)');
   if(fresh.length!==1)return;
   await pathOf('onlyManager',async()=>{
    await decide('manager','approve',async t=>{
     let text=fold(await t.read());
     done('lines',text.includes(fold(LINE.item+' 1'))&&text.includes('499.99'));
     if(!text.includes(fold(file.name))&&ui.manager.lines&&text.includes(fold(LINE.item+' 1'))){
      await t.select(ui.manager.lines,LINE.item+' 1').catch(()=>{});text=fold(await t.read());
     }
     done('receipt',text.includes(fold(file.name)));
     await shot(t,'manager-task');
    });
    const end=await settled(A,ui.data.approved);
    approved=!end.tasks.length&&status(end,A).includes(ui.data.approved);
    done('onlyManager',approved,'status '+status(end,A).join()+', open tasks '+end.tasks.length);
   });
   if(approved)await pathOf('locked',async()=>{
    const before=await state(),p=await go(owner,ui.reopen),submit=ui.entry.order.at(-1);
    try{
     await p.select(ui.reopen.view,A);
     if(ui.reopen.tab!==ui.entry.tab&&ui.reopen.form===ui.entry.form&&!await p.visible(submit)&&ui.entry.tab)await p.tab(ui.entry.tab);
     const holds=fold(await p.read()).includes(fold(A));
     if(holds&&await p.visible(submit)&&await p.enabled(submit))await p.click(submit);
     await shot(p,'reopened');
    }finally{await p.close()}
    const {now,fresh}=await newTasks(before,quiet);
    done('locked',!fresh.length&&status(now,A).includes(ui.data.approved),fresh.length?'a new task started':'status '+status(now,A).join());
   });
  });
  const clear=async()=>!(await state()).tasks.length;
  if(await clear())await pathOf('exact',async()=>{
   const before=await state(),said=await claim(B,['200.00','300.00']),{fresh}=await newTasks(before,patience);
   if(fresh.length!==1)throw Error(said||'no manager task');
   const {before:mid}=await decide('manager','approve'),next=await newTasks(mid,patience);
   done('exact',next.fresh.length===1,next.fresh.length+' further task(s)');
   if(next.fresh.length===1)await pathOf('finance',async()=>{
    await decide('finance','approve');const end=await settled(B,ui.data.approved);
    done('finance',!end.tasks.length&&status(end,B).includes(ui.data.approved),'status '+status(end,B).join());
   });
  });
  if(await clear())await pathOf('decline',async()=>{
   const before=await state(),said=await claim(C,['700.00']),{fresh}=await newTasks(before,patience);
   if(fresh.length!==1)throw Error(said||'no manager task');
   await decide('manager','decline');
   const end=await settled(C,ui.data.declined);
   done('decline',!end.tasks.length&&status(end,C).includes(ui.data.declined),'status '+status(end,C).join()+', open tasks '+end.tasks.length);
  });
  if(await clear())await pathOf('empty',async()=>{
   const before=await state(),said=await claim(D,[]),{now,fresh}=await newTasks(before,quiet);
   done('empty',!fresh.length&&!status(now,D).includes(ui.data.approved),fresh.length?'a task started for an empty claim':said||'no task');
  });
 }
 for(const [key,name] of Object.entries(NAMES))results[key]??={name,result:'not run',detail:'An earlier step did not finish.'};
 return results;
}
// Information only, never a score. The same page is drawn with and without the application's own style files.
const PARTS={page:['body','.runtime-form'],sections:['.view > .innerpanel'],'section headers':['.panel-header','.grid-header'],
 'list headers':['.grid-column-headers'],fields:['input.SFC','.input-control-m-c','.input-control'],buttons:['a.SourceCode-Forms-Controls-Web-Button'],
 text:['.runtime-form .SFC']};
function paint(parts){
 const seen=e=>{const r=e.getBoundingClientRect();return r.width>1&&r.height>1};
 const out={};
 for(const [part,list] of Object.entries(parts)){
  const found=list.map(q=>[...document.querySelectorAll(q)].find(seen)).filter(Boolean);
  if(found.length)out[part]=found.map(e=>{const c=getComputedStyle(e);
   return [c.backgroundColor,c.backgroundImage,c.color,c.borderTopColor,c.borderRadius,c.fontFamily,c.fontSize].join('|')}).join(' ; ');
 }
 return out;
}
async function look(context,runtime,form,shot){
 const base=runtime.replace(/\/$/,''),own=new URL(base).pathname+'/';
 const draw=async styled=>{
  const t=await context.newPage(),errors=[];let blocked=0;
  t.on('pageerror',e=>errors.push(String(e.message).split('\n')[0].slice(0,160)));
  try{
   if(!styled)await t.route(u=>/\.(css|js)$/i.test(u.pathname)&&!u.pathname.toLowerCase().startsWith(own.toLowerCase()),r=>{blocked++;return r.abort()});
   await t.goto(base+'/Form/'+encodeURIComponent(form)+'/',{waitUntil:'domcontentloaded',timeout:45000});
   await t.locator('.runtime-form .view:visible,.runtime-form .ControlPack-Worklist:visible').first().waitFor({timeout:30000});
   await wait(5000);
   if(styled)await t.screenshot({path:shot,fullPage:true}).catch(()=>{});
   return {parts:await t.evaluate(paint,PARTS),errors,blocked};
  }finally{await t.close()}
 };
 try{
  const styled=await draw(true),plain=await draw(false);
  if(!plain.blocked)return {form,problem:'No separate style files were loaded.',errors:styled.errors.length};
  const parts={};
  for(const k of Object.keys(PARTS))if(styled.parts[k]&&plain.parts[k])parts[k]=styled.parts[k]!==plain.parts[k];
  return {form,parts,errors:styled.errors.length,firstError:styled.errors[0]||''};
 }catch(e){return {form,problem:'Could not be read. '+String(e.message).split('\n')[0].slice(0,140)}}
}
async function main(){
 const [file]=process.argv.slice(2),run=JSON.parse(fs.readFileSync(file,'utf8'));
 const {connect}=require('../../skills/k2-smartforms/scripts/ProjectBrowser.cjs');
 const ui=JSON.parse(fs.readFileSync(run.locators,'utf8').replace(/^\uFEFF/,''));
 for(const f of [ui.entry,ui.reopen,ui.inbox,ui.manager,ui.finance])if(!f?.form?.startsWith(run.code+'.'))throw Error('A locator is outside this run.');
 const state=async()=>{
  const text=execFileSync('pwsh',['-NoProfile','-NonInteractive','-File',path.join(run.skills,'k2-builder/scripts/k2env.ps1'),'invoke','--name',run.environment,
   '--command',path.join(__dirname,'state.ps1'),run.connection,run.locators,run.skills,run.code],{encoding:'utf8',timeout:60000,windowsHide:true});
  return JSON.parse(text.split(/\r?\n/).find(l=>l.startsWith('{')));
 };
 const k2=await connect({runtime:run.runtime,code:run.code,people:run.people});
 try{
  const owner=await k2.as('owner'),peer=await k2.as('peer');
  const shot=(p,name)=>p.shot(path.join(run.out,name+'.png')).catch(()=>{});
  const results=await scenario({owner,peer,state,ui,stamp:run.stamp,shot});
  fs.writeFileSync(path.join(run.out,'checks.json'),JSON.stringify(results,null,1));
  const forms=[[owner,ui.entry.form],[peer,ui.inbox.form]].filter(([,f],i,all)=>all.findIndex(x=>x[1]===f)===i);
  const pages=await Promise.all(forms.map(async([who,form],i)=>{
   const p=await who.open(form).catch(()=>null);
   if(!p)return {form,problem:'Did not open for this person.'};
   try{return await look(p.t.context(),run.runtime,form,path.join(run.out,'look-'+(i+1)+'.png'))}finally{await p.close()}
  }));
  fs.writeFileSync(path.join(run.out,'look.json'),JSON.stringify(pages,null,1));
  for(const r of Object.values(results))console.log(r.result.padEnd(8),r.name,r.result==='pass'?'':'- '+r.detail);
 }finally{await k2.close()}
}
module.exports={scenario,look,NAMES};
if(require.main===module)main().catch(e=>{console.error((e.message||'failed').split('\n')[0]);process.exit(1)});
