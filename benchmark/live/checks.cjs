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
 records:'Each attendee is a record of their own',
 date:'The course date is the same on every page',
 approve:'An approved booking is confirmed',
 decline:'A declined booking is not confirmed',
 empty:'A booking without attendees is refused',
 exact:'A booking that exactly fills a date is confirmed',
 full:'A booking that does not fit joins the waiting list',
 cancel:'A confirmed booking can be cancelled',
 offer:'The freed places are offered to the waiting booking'};
const PEOPLE=['Asha Lindqvist','Tomas Okafor'];
const times=text=>text.split(fold(PEOPLE[1])).length-1;
// How a page can write the course date, and how it looks with day and month swapped. The test browser puts the day first.
const MONTHS=['January','February','March','April','May','June','July','August','September','October','November','December'];
const written=(y,m,d)=>{
 const month='(?:'+MONTHS[m-1]+'|'+MONTHS[m-1].slice(0,3)+')',day='0?'+d,num='0?'+m;
 return new RegExp('(?<!\\d)(?:'+[y+'[-/.]'+num+'[-/.]'+day,day+'[-/.]'+num+'[-/.]'+y,day+'(?:st|nd|rd|th)?[ -]'+month+',?[ -]'+y,month+' '+day+'(?:st|nd|rd|th)?,? '+y].join('|')+')(?!\\d)','i')};
const dates=(texts,iso)=>{
 const [y,m,d]=iso.split('-').map(Number),wrong=written(y,d,m),right=written(y,m,d);
 const bad=texts.map(t=>[t.page,t.text.match(wrong)?.[0]]).find(x=>x[1]);
 if(bad)return [false,bad[0]+' shows '+bad[1]+' for '+iso,true];
 // A date-time copied into a text field keeps its UTC form. East of London it then names the day before, west of it the wrong hour.
 const eve=new Date(Date.UTC(y,m-1,d-1)).toISOString().slice(0,10),raw=new RegExp(eve+'[T ]\\d\\d:\\d\\d(?::\\d\\d)?(?:\\.\\d+)?Z');
 const early=texts.map(t=>[t.page,t.text.match(raw)?.[0]]).find(x=>x[1]);
 if(early)return [false,early[0]+' shows '+early[1]+' for '+iso];
 return texts.some(t=>right.test(t.text))?[true,'']:[false,'no page shows '+iso];
};
const greeted=new Set();
let first=0;

async function scenario({owner,peer,state:server,ui,stamp,shot,people={},quiet=12000,patience=30000,date=null,stored=null,serverSwaps=false}){
 const results={};
 // What the pages say while the test uses them. The demo rows are on the start page before the first booking.
 const texts=[],keep=async(p,page)=>{if(date)texts.push({page,text:await p.read().catch(()=>'')})};
 // Tasks the build left open stay untouched. Only tasks started here count.
 let left=null,count=0;
 // K2 lists one approval once per person who may take it. Count the approval, not the people.
 const state=async()=>{
  const s=await server();
  // Some designs let the manager decide on an ordinary page. A record waiting for approval then takes the place of the task.
  if(ui.approval)s.tasks=s.rows.filter(r=>same(r.status,ui.approval.pending)).map(r=>({instance:r.key,task:'page',user:people.peer}));
  const one=new Map([...s.tasks].sort((a,b)=>same(a.user,people.peer)-same(b.user,people.peer)).map(t=>[t.instance+'|'+t.task,t]));
  return {...s,tasks:[...one.values()].filter(t=>!left?.has(t.instance))};
 };
 const done=(key,ok,detail='')=>{results[key]={name:NAMES[key],result:ok?'pass':'fail',detail}};
 const swap=(v,x)=>String(v).replace(/\{(\w+)\}/g,(m,k)=>k in x?x[k]:m);
 const same=(a,b)=>fold(a??'')===fold(b??'');
 const go=async(user,where)=>{const p=await user.open(where.form);
  // A page can greet people with a message. They close it and carry on, so note it and do the same.
  const greeting=p.message?await p.message():'';if(greeting&&!greeted.has(where.form)){greeted.add(where.form);console.log('note     '+where.form+' opens with a message: '+greeting)}
  if(where.tab&&await p.hasTabs())await p.tab(where.tab);return p};
 const enter=async(p,x)=>{
  const l=ui.attendee;
  // Some designs take the names as one text, filled by another step. There is no list or row to add to then.
  if(!l){if(ui.book.steps.some(s=>/\{(people|person)\}/.test(s.with||'')))return;throw Error('The page mapping does not say where attendees go.')}
  if(l.controls){
   for(const [k,v] of Object.entries(l.controls))await p.fill(k,swap(v,x));
   const said=await p.click(l.add);if(said)throw Error('Adding an attendee showed: '+said);
   return;
  }
  const list=p.list(l.list);await list.add();
  // The mapping can hold the property name, such as FullName, where the page shows Full Name.
  const heads=p.t?.locator?(await p.t.locator('.grid[name='+JSON.stringify(l.list)+'] td[role=columnheader]:visible').allTextContents()).map(h=>h.replace(/\s+/g,' ').trim()):[];
  const plain=h=>fold(h).replace(/[^\p{L}\p{N}]/gu,'');
  const heading=k=>{const near=heads.filter(h=>plain(h)===plain(k));return heads.includes(k)||near.length!==1?k:near[0]};
  for(const [k,v] of Object.entries(l.columns))await list.set(heading(k),swap(v,x));
  // A list with one column can keep its row open after Enter. The next Add or the submit button then takes the row, as it does for a person.
  // The saved booking and the manager's page show whether every attendee arrived.
  await list.accept();
 };
 // Runs the person's steps once. A message is returned, never retried.
 // K2's generated lookup drop-down has no control name on the page. Find it in the cell of its label.
 const fill=async(p,name,value)=>{
  if(p.t?.locator&&!await p.t.locator('[name='+JSON.stringify(name)+']:visible,[name='+JSON.stringify(name+' host')+']:visible').count()){
   const label='[name='+JSON.stringify(name.replace(/ (Text Box|Drop-?down( List)?)$/i,'')+' Label')+']';
   const drop=p.t.locator('.editor-cell').filter({has:p.t.locator(label)}).locator('a.dropdown:visible');
   if(await drop.count()===1){
    await drop.scrollIntoViewIfNeeded();await wait(300);await drop.click();
    const row=p.t.getByText(String(value),{exact:true}).filter({visible:true}).last();
    await row.waitFor();await row.click();await wait(300);return;
   }
  }
  await p.fill(name,value).catch(async e=>{
   // A label can hold more than the mapping says, such as course and date. A person still finds the only one with this name.
   const near=p.t?.locator?p.t.locator('.drop-menu:visible span:visible').filter({hasText:String(value)}):null;
   if(!near||await near.count()!==1)throw e;
   await near.click();await wait(300);
  });
 };
 const steps=async(where,x,attendees,name)=>{
  const p=await go(owner,where);let said='';
  try{
   for(const step of where.steps){
    if(step.tab){if(await p.hasTabs())await p.tab(swap(step.tab,x))}
    // A list can show the course inside a longer text, such as course and date. Then the record's own number finds the row.
    else if(step.select)await p.select(step.in,swap(step.select,x)).catch(async e=>{
     if(step.select==='{course}'&&x.reference)return p.select(step.in,x.reference);
     // A list can hide the record's number. The person then knows the row by its other texts. The hidden number tells the test which row that is.
     if(step.select!=='{reference}'||!p.t?.locator)throw e;
     const row=p.t.locator('.grid[name='+JSON.stringify(step.in)+'] .grid-body tr:visible').filter({has:p.t.getByText(String(x.reference),{exact:true})});
     if(await row.count()!==1)throw e;
     await row.locator('td:visible').first().click();await wait(800);
    });
    else if(step.fill)await fill(p,step.fill,swap(step.with,x)).catch(e=>{throw Object.assign(e,{unfilled:step.with})});
    else if(step.attendees){for(const [i,person] of attendees.entries())await enter(p,{person,number:i+1,email:person.toLowerCase().replace(' ','.')+'@example.test'})}
    else if(step.click){
     // A step before this one may have opened another page. Wait for it as a person would.
     for(let n=0;n<40&&!await p.visible(step.click).catch(()=>false);n++)await new Promise(r=>setTimeout(r,500));
     if(!await p.visible(step.click)){said='Button not available: '+step.click;break}
     if(await p.enabled(step.click)===false){said='Button disabled: '+step.click;break}
     said=await p.click(step.click);if(said&&!attendees?.length)break;
    }
   }
   await shot(p,name);await keep(p,where.form);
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
  const send=number=>steps(ui.book,{number,person:PEOPLE[0],people:attendees.join('\n'),course,...ui.choices?.[course],note,reference:note},attendees,name);
  // A choice of places can start at 1. Someone who forgets the names then picks that. Nothing was sent yet.
  const said=await send(attendees.length).catch(e=>{if(attendees.length||!/\{number\}/.test(e.unfilled||''))throw e;return send(1)});
  const settled=s=>fresh(s,before).length||added(s,before).some(r=>same(r.status,ui.records.waiting))||added(s,before,'waiting').length;
  const {s}=await until(settled,attendees.length?patience:quiet);
  const rows=added(s,before),queue=added(s,before,'waiting');
  return {before,said,s,note,tasks:fresh(s,before),rows,key:rows[0]?.key,...(queue.length?{waiting:queue[0].key}:{})};
 };
 const onPage=async(t,action,look)=>{
  const where=ui.approval[action],p=await go(peer,where);
  try{
   for(const step of where.steps){
    if(step.tab){if(await p.hasTabs())await p.tab(step.tab)}
    else if(step.select)await p.select(step.in,swap(step.select,{reference:t.instance}));
    else if(step.fill)await p.fill(step.fill,swap(step.with,{reference:t.instance}));
    else if(step.click){
     if(look)await look(p);
     const said=await p.click(step.click);await shot(p,'manager-'+action+'-'+count);return said;
    }
   }
   throw Error('No button ends the '+action+' steps.');
  }finally{await p.close()}
 };
 const decide=async(t,action,look)=>{
  if(ui.approval)return onPage(t,action,look);
  // Without a task list in the application, open the task by its own link, as K2's own list or a message would.
  const p=ui.inbox?await go(peer,ui.inbox):null;let d;
  try{
   d=!p?await peer.open(ui.decide.form,{SN:t.serial,WorkId:t.record}):await peer.task(p,{process:t.process.split('\\').pop(),instance:t.instance,form:ui.decide.form,wait:patience});
   if(!d)throw Error('The task is not in the manager\'s list.');
   if(look)await look(d);
   if(ui.decide.comment){await show(d,ui.decide.comment);await d.fill(ui.decide.comment,'Browser check: '+action)}
   await show(d,ui.decide[action]);
   const said=await d.click(ui.decide[action]);
   if(!d.t.isClosed())await shot(d,'manager-'+action+'-'+count);
   return said;
  }finally{if(d)await d.close();if(p)await p.close()}
 };
 // A task page can spread over tabs. A person looks through them, so reading and finding a button do too.
 const tabsOf=async p=>p.t.locator&&await p.hasTabs()?(await p.t.locator('.tab-text:visible').allTextContents()).map(x=>x.trim()):[];
 const readAll=async p=>{let text=await p.read();for(const name of (await tabsOf(p)).slice(1)){await p.tab(name);text+=' '+await p.read()}return text};
 const show=async(p,control)=>{for(const name of await tabsOf(p)){if(await p.visible(control))return;await p.tab(name)}};
 // One failed step stops its own path only. Later checks on that path stay "not run".
 const pathOf=async(key,fn)=>{
  try{await fn()}catch(e){if(!results[key])done(key,false,(e.message||'failed').split('\n')[0].slice(0,220))}
 };
 const need=b=>{if(b.tasks.length!==1)throw Error(b.said||b.tasks.length+' manager task(s), status '+status(b.s,b.key));return {...b.tasks[0],record:b.key}};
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
    await decide(need(b),'approve',async t=>{
     await shot(t,'manager-task');
     const whole=await readAll(t),text=fold(whole);if(date)texts.push({page:ui.decide?.form||ui.approval.approve.form,text:whole});
     const seen=PEOPLE.filter(n=>text.includes(fold(n))||n.split(' ').every(w=>text.includes(fold(w))));
     done('attendees',seen.length===PEOPLE.length,seen.length+' of '+PEOPLE.length);
     first=times(text);
     done('course',text.includes('check a'));
    });
    const {s,hit}=await until(s=>same(status(s,b.key),ui.records.confirmed),patience);
    done('approve',Boolean(hit),'status '+status(s,b.key));
   });
  });
  await pathOf('decline',async()=>{
   const b=await book('Check A',PEOPLE,'booking-declined');
   await decide(need(b),'decline',async t=>{
    // The same people booked twice. Seeing them more often now means the page lists other bookings too.
    if(!ui.approval&&first&&results.attendees?.result==='pass'&&times(fold(await readAll(t)))>first)done('attendees',false,'also shows attendees of other bookings');
   });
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
   // Some designs ask the manager first. Others show the booking as waiting while the manager still has to decide.
   if(second.tasks.length===1){
    await decide(need(second),'approve');
    const later=await until(s=>waits(s,second)||added(s,second.before,'waiting').length,patience);
    const queue=added(later.s,second.before,'waiting');if(queue.length)second.waiting=queue[0].key;
    second.s=later.s;
   }
   done('full',waits(second.s,second),second.said||'status '+status(second.s,second.key));
   if(results.full.result!=='pass')return;
   // What the person typed as the reference is what the list shows. Otherwise it is the record's key.
   const typed=ui.book.steps.some(s=>/\{reference\}/.test(s.with||''));
   await pathOf('cancel',async()=>{
    if(!ui.cancel)throw Error('The application has no way to cancel a booking.');
    const before=await state(),said=await steps(ui.cancel,{...ui.choices?.['Check B'],course:'Check B',reference:typed?first.note:first.key,note:first.note},null,'cancelled');
    const gone=s=>!same(status(s,first.key),ui.records.confirmed);
    let now=await until(s=>gone(s)||fresh(s,before).length,patience);
    // A cancellation may need the manager as well.
    if(!now.hit||!gone(now.s)){
     const t=fresh(now.s,before).filter(x=>x.instance!==second.key);if(t.length!==1)throw Error(said||'The booking stayed confirmed.');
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
 // Older runs have no agreed date. They keep the checks they were built with.
 if(results.book?.result==='pass'){
  if(date){
   const [ok,detail,swapped]=dates(texts,date);done('date',ok,detail);
   // The server itself swaps a loaded date here. The page cannot show whether the application would do it too.
   if(serverSwaps&&swapped)results.date={...results.date,result:'server',detail:results.date.detail+'. This K2 server swaps day and month, so it is not counted.'};
  }
  if(stored)await pathOf('records',async()=>{const own=await stored();done('records',own.length>0,own.join(', ')||'the names are kept in one text')});
 }
 for(const [key,name] of Object.entries(NAMES))if((key!=='date'||date)&&(key!=='records'||stored))results[key]??={name,result:'not run',detail:'An earlier step did not finish.'};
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
  const t=await context.newPage(),errors=[],missing=[];let blocked=0;
  // A menu script can ask for a sheet that nobody hosts. The menu then works without any style.
  t.on('response',r=>{const u=new URL(r.url());if(r.status()>=400&&/\.(css|js)$/i.test(u.pathname)&&!u.pathname.toLowerCase().startsWith(own.toLowerCase()))missing.push(u.pathname)});
  t.on('pageerror',e=>errors.push(String(e.message).split('\n')[0].slice(0,160)));
  try{
   if(!styled)await t.route(u=>/\.(css|js)$/i.test(u.pathname)&&!u.pathname.toLowerCase().startsWith(own.toLowerCase()),r=>{blocked++;return r.abort()});
   await t.goto(base+'/Form/'+encodeURIComponent(form)+'/',{waitUntil:'domcontentloaded',timeout:45000});
   await t.locator('.runtime-form .view:visible,.runtime-form .ControlPack-Worklist:visible').first().waitFor({timeout:30000});
   await wait(5000);
   if(styled)await t.screenshot({path:shot,fullPage:true}).catch(()=>{});
   return {parts:await t.evaluate(paint,PARTS),errors,blocked,missing:[...new Set(missing)]};
  }finally{await t.close()}
 };
 try{
  const styled=await draw(true),plain=await draw(false);
  if(!plain.blocked)return {form,problem:'No separate style files were loaded.',errors:styled.errors.length};
  const parts={};
  for(const k of Object.keys(PARTS))if(styled.parts[k]&&plain.parts[k])parts[k]=styled.parts[k]!==plain.parts[k];
  return {form,parts,...(styled.missing.length?{missing:styled.missing}:{}),errors:styled.errors.length,firstError:styled.errors[0]||''};
 }catch(e){return {form,problem:'Could not be read. '+String(e.message).split('\n')[0].slice(0,140)}}
}
// K2's own task list belongs to no application. Its tasks are opened by their links.
function ownTasks(ui){
 if(!ui.inbox||/^[A-Z]{3,4}\./.test(ui.inbox.form||''))return false;
 delete ui.inbox;return true;
}
async function main(){
 const [file]=process.argv.slice(2),run=JSON.parse(fs.readFileSync(file,'utf8'));
 const {connect}=require('../../skills/k2-smartforms/scripts/ProjectBrowser.cjs');
 const ui=JSON.parse(fs.readFileSync(run.locators,'utf8').replace(/^\uFEFF/,''));
 const general=ownTasks(ui);
 for(const f of [ui.start,ui.book,...(ui.cancel?[ui.cancel]:[]),...(ui.approval?[ui.approval.approve,ui.approval.decline]:[...(ui.inbox?[ui.inbox]:[]),ui.decide])])if(!f?.form?.startsWith(run.code+'.'))throw Error('A locator is outside this run.');
 const state=async()=>{
  const text=execFileSync('pwsh',['-NoProfile','-NonInteractive','-File',path.join(run.skills,'k2-builder/scripts/k2env.ps1'),'invoke','--name',run.environment,
   '--command',path.join(__dirname,'state.ps1'),run.connection,run.locators,run.skills,run.code],{encoding:'utf8',timeout:60000,windowsHide:true});
  return JSON.parse(text.split(/\r?\n/).find(l=>l.startsWith('{')));
 };
 const k2=await connect({runtime:run.runtime,code:run.code,people:run.people,localhost:true});
 try{
  const owner=await k2.as('owner'),peer=await k2.as('peer');
  const shot=(p,name)=>p.shot(path.join(run.out,name+'.png')).catch(()=>{});
  const stored=()=>{
   const text=execFileSync('pwsh',['-NoProfile','-NonInteractive','-File',path.join(run.skills,'k2-builder/scripts/k2env.ps1'),'invoke','--name',run.environment,
    '--command',path.join(__dirname,'people.ps1'),run.connection,run.skills,run.code,run.built],{encoding:'utf8',timeout:60000,windowsHide:true});
   return JSON.parse(text.split(/\r?\n/).find(l=>l.startsWith('{'))).own;
  };
  const results=await scenario({owner,peer,state,ui,stamp:run.stamp,shot,people:run.people,...(run.date?{date:run.date,stored,serverSwaps:run.serverSwaps}:{})});
  fs.writeFileSync(path.join(run.out,'checks.json'),JSON.stringify(results,null,1));
  const forms=[[owner,ui.start.form],[owner,ui.book.form],...(ui.approval?[[peer,ui.approval.approve.form]]:[...(ui.inbox?[[peer,ui.inbox.form]]:[]),[peer,ui.decide.form]])].filter(([,f],i,all)=>all.findIndex(x=>x[1]===f)===i);
  const pages=await Promise.all(forms.map(async([who,form],i)=>{
   const p=await who.open(form).catch(()=>null);
   if(!p)return {form,problem:'Did not open for this person.'};
   try{return await look(p.t.context(),run.runtime,form,path.join(run.out,'look-'+(i+1)+'.png'))}finally{await p.close()}
  }));
  fs.writeFileSync(path.join(run.out,'look.json'),JSON.stringify(pages,null,1));
  if(general)console.log('note     The manager uses the general K2 task list. The checks opened each task by its link.');
  else if(!ui.approval&&!ui.inbox)console.log('note     No page shows the manager their tasks. The checks opened each task by its link.');
  if(ui.approval)console.log('note     The manager decides on a page. No K2 task is created.');
  for(const r of Object.values(results))console.log(r.result.padEnd(8),r.name,r.result==='pass'?'':'- '+r.detail);
 }finally{await k2.close()}
}
module.exports={scenario,look,dates,ownTasks,NAMES};
if(require.main===module)main().catch(e=>{console.error((e.message||'failed').split('\n')[0]);process.exit(1)});
