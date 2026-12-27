'use strict';
// Browser checks for one finished live build. Each result is pass, fail or not run, with a reason.
const fs=require('node:fs'),path=require('node:path'),{execFileSync}=require('node:child_process');
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const fold=s=>String(s).normalize('NFKC').replace(/\s+/g,' ').toLowerCase();
const NAMES={
 demo:'Demo bookings exist before testing',
 home:'The start page opens for the person who books',
 book:'A booking with two attendees reaches the manager',
 attendees:'The manager sees every attendee',
 course:'The manager sees which course it is',
 approve:'An approved booking is confirmed',
 decline:'A declined booking is not confirmed',
 empty:'A booking without attendees is refused',
 exact:'A booking that exactly fills a date is confirmed',
 full:'A booking that does not fit joins the waiting list',
 cancel:'A confirmed booking can be cancelled',
 offer:'The freed places are offered to the waiting booking'};
const PEOPLE=['Asha Lindqvist','Tomas Okafor'];

async function scenario({owner,peer,state:server,ui,stamp,shot,people={},quiet=12000,patience=30000}){
 const results={};
 // Tasks the build left open stay untouched. Only tasks started here count.
 let left=null,count=0;
 const state=async()=>{const s=await server();return left?{...s,tasks:s.tasks.filter(t=>!left.has(t.instance))}:s};
 const done=(key,ok,detail='')=>{results[key]={name:NAMES[key],result:ok?'pass':'fail',detail}};
 const swap=(v,x)=>String(v).replace(/\{(\w+)\}/g,(m,k)=>k in x?x[k]:m);
 const same=(a,b)=>fold(a??'')===fold(b??'');
 const go=async(user,where)=>{const p=await user.open(where.form);if(where.tab&&await p.hasTabs())await p.tab(where.tab);return p};
 const enter=async(p,x)=>{
  const l=ui.attendee;
  if(l.controls){
   for(const [k,v] of Object.entries(l.controls))await p.fill(k,swap(v,x));
   const said=await p.click(l.add);if(said)throw Error('Adding an attendee showed: '+said);
   return;
  }
  const list=p.list(l.list);await list.add();
  for(const [k,v] of Object.entries(l.columns))await list.set(k,swap(v,x));
  if(!await list.accept())throw Error('The list refused a complete attendee.');
 };
 // Runs the person's steps once. A message is returned, never retried.
 const steps=async(where,x,attendees,name)=>{
  const p=await go(owner,where);let said='';
  try{
   for(const step of where.steps){
    if(step.tab){if(await p.hasTabs())await p.tab(swap(step.tab,x))}
    else if(step.select)await p.select(step.in,swap(step.select,x));
    else if(step.fill)await p.fill(step.fill,swap(step.with,x));
    else if(step.attendees){for(const [i,person] of attendees.entries())await enter(p,{person,number:i+1,email:person.toLowerCase().replace(' ','.')+'@example.test'})}
    else if(step.click){
     if(!await p.visible(step.click)){said='Button not available: '+step.click;break}
     if(await p.enabled(step.click)===false){said='Button disabled: '+step.click;break}
     said=await p.click(step.click);if(said&&!attendees?.length)break;
    }
   }
   await shot(p,name);
   return said;
  }finally{await p.close()}
 };
 const until=async(test,ms)=>{const end=Date.now()+ms;for(;;){const s=await state(),hit=test(s);if(hit||Date.now()>end)return {s,hit};await wait(1500)}};
 const fresh=(s,before)=>{const known=new Set(before.tasks.map(t=>t.instance+'|'+t.task));return s.tasks.filter(t=>!known.has(t.instance+'|'+t.task))};
 const added=(s,before,list='rows')=>{const known=new Set((before[list]||[]).map(r=>r.key));return (s[list]||[]).filter(r=>!known.has(r.key))};
 const status=(s,key)=>s.rows.find(r=>r.key===key)?.status??'';
 const waits=(s,made)=>made.waiting!==undefined?(s.waiting||[]).some(r=>r.key===made.waiting&&same(r.status,ui.waitingList.waiting))
  :same(status(s,made.key),ui.records.waiting);
 // Sends one booking and names the record, the waiting entry and the task it created.
 const book=async(course,attendees,name)=>{
  const before=await state(),note='Check '+stamp+'-'+(++count);
  const said=await steps(ui.book,{number:attendees.length,person:PEOPLE[0],...ui.choices?.[course],course,note,reference:note},attendees,name);
  const settled=s=>fresh(s,before).length||added(s,before).some(r=>same(r.status,ui.records.waiting))||added(s,before,'waiting').length;
  const {s}=await until(settled,attendees.length?patience:quiet);
  const rows=added(s,before),queue=added(s,before,'waiting');
  return {before,said,s,note,tasks:fresh(s,before),rows,key:rows[0]?.key,...(queue.length?{waiting:queue[0].key}:{})};
 };
 const decide=async(t,action,look)=>{
  const p=await go(peer,ui.inbox);let d;
  try{
   d=await peer.task(p,{process:t.process.split('\\').pop(),instance:t.instance,form:ui.decide.form,wait:patience});
   if(!d)throw Error('The task is not in the manager\'s list.');
   if(look)await look(d);
   const said=await d.click(ui.decide[action]);
   if(!d.t.isClosed())await shot(d,'manager-'+action+'-'+count);
   return said;
  }finally{if(d)await d.close();await p.close()}
 };
 // One failed step stops its own path only. Later checks on that path stay "not run".
 const pathOf=async(key,fn)=>{
  try{await fn()}catch(e){if(!results[key])done(key,false,(e.message||'failed').split('\n')[0].slice(0,220))}
 };
 const need=b=>{if(b.tasks.length!==1)throw Error(b.said||b.tasks.length+' manager task(s), status '+status(b.s,b.key));return b.tasks[0]};
 const confirm=async(b,key)=>{
  await decide(need(b),'approve');
  const {s,hit}=await until(s=>same(status(s,b.key),ui.records.confirmed),patience);
  done(key,Boolean(hit),'status '+status(s,b.key));return Boolean(hit);
 };
 const start=await state();left=new Set(start.tasks.map(t=>t.instance));
 done('demo',start.rows.length>0,start.rows.length+' rows');
 await pathOf('home',async()=>{const p=await go(owner,ui.start);await p.read();await shot(p,'home');await p.close();done('home',true)});
 if(results.home.result==='pass'){
  await pathOf('book',async()=>{
   const b=await book('Check A',PEOPLE,'booking');
   done('book',b.tasks.length===1&&b.rows.length===1,b.said||b.tasks.length+' task(s), '+b.rows.length+' record(s)');
   if(b.tasks.length!==1)return;
   await pathOf('approve',async()=>{
    await decide(b.tasks[0],'approve',async t=>{
     const text=fold(await t.read()),seen=PEOPLE.filter(n=>text.includes(fold(n))||n.split(' ').every(w=>text.includes(fold(w))));
     done('attendees',seen.length===PEOPLE.length,seen.length+' of '+PEOPLE.length);
     done('course',text.includes('check a'));
     await shot(t,'manager-task');
    });
    const {s,hit}=await until(s=>same(status(s,b.key),ui.records.confirmed),patience);
    done('approve',Boolean(hit),'status '+status(s,b.key));
   });
  });
  await pathOf('decline',async()=>{
   const b=await book('Check A',PEOPLE,'booking-declined');
   await decide(need(b),'decline');
   const {s,hit}=await until(s=>same(status(s,b.key),ui.records.declined),patience);
   done('decline',Boolean(hit),'status '+status(s,b.key));
  });
  // A refusal only counts when a normal booking works. Otherwise a missing button would pass here.
  if(results.book?.result==='pass')await pathOf('empty',async()=>{
   const b=await book('Check A',[],'booking-empty');
   done('empty',!b.tasks.length&&!b.rows.some(r=>same(r.status,ui.records.confirmed)||same(r.status,ui.records.waiting)),b.tasks.length?'a task started':b.said||'no task');
  });
  await pathOf('exact',async()=>{await confirm(await book('Check C',PEOPLE,'booking-exact'),'exact')});
  await pathOf('full',async()=>{
   const first=await book('Check B',PEOPLE,'booking-first');
   await decide(need(first),'approve');
   if(!(await until(s=>same(status(s,first.key),ui.records.confirmed),patience)).hit)throw Error('The first booking was not confirmed.');
   const second=await book('Check B',[...PEOPLE].reverse(),'booking-waiting');
   // Some designs ask the manager first and check the places afterwards.
   if(second.tasks.length===1&&!waits(second.s,second)){
    await decide(second.tasks[0],'approve');
    const later=await until(s=>waits(s,second)||added(s,second.before,'waiting').length,patience);
    const queue=added(later.s,second.before,'waiting');if(queue.length)second.waiting=queue[0].key;
    second.s=later.s;
   }
   done('full',waits(second.s,second),second.said||'status '+status(second.s,second.key));
   if(results.full.result!=='pass')return;
   await pathOf('cancel',async()=>{
    const before=await state(),said=await steps(ui.cancel,{...ui.choices?.['Check B'],course:'Check B',reference:first.key,note:first.note},null,'cancelled');
    const gone=s=>!same(status(s,first.key),ui.records.confirmed);
    let now=await until(s=>gone(s)||fresh(s,before).length,patience);
    // A cancellation may need the manager as well.
    if(!now.hit||!gone(now.s)){
     const t=fresh(now.s,before);if(t.length!==1)throw Error(said||'The booking stayed confirmed.');
     await decide(t[0],'approve');now=await until(gone,patience);
    }
    done('cancel',gone(now.s),'status '+status(now.s,first.key));
    if(!gone(now.s))return;
    const offered=await until(s=>!waits(s,second)||fresh(s,before).length,patience),t=fresh(offered.s,before);
    done('offer',Boolean(offered.hit)&&!same(status(offered.s,second.key),ui.records.declined),
     'status '+status(offered.s,second.key)+(t.length?', new task for '+(same(t[0].user,people.peer)?'the manager':'the person who booked'):''));
   });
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
 for(const f of [ui.start,ui.book,ui.cancel,ui.inbox,ui.decide])if(!f?.form?.startsWith(run.code+'.'))throw Error('A locator is outside this run.');
 const state=async()=>{
  const text=execFileSync('pwsh',['-NoProfile','-NonInteractive','-File',path.join(run.skills,'k2-builder/scripts/k2env.ps1'),'invoke','--name',run.environment,
   '--command',path.join(__dirname,'state.ps1'),run.connection,run.locators,run.skills,run.code],{encoding:'utf8',timeout:60000,windowsHide:true});
  return JSON.parse(text.split(/\r?\n/).find(l=>l.startsWith('{')));
 };
 const k2=await connect({runtime:run.runtime,code:run.code,people:run.people});
 try{
  const owner=await k2.as('owner'),peer=await k2.as('peer');
  const shot=(p,name)=>p.shot(path.join(run.out,name+'.png')).catch(()=>{});
  const results=await scenario({owner,peer,state,ui,stamp:run.stamp,shot,people:run.people});
  fs.writeFileSync(path.join(run.out,'checks.json'),JSON.stringify(results,null,1));
  const forms=[[owner,ui.start.form],[owner,ui.book.form],[peer,ui.inbox.form],[peer,ui.decide.form]].filter(([,f],i,all)=>all.findIndex(x=>x[1]===f)===i);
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
