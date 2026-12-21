'use strict';
// Read only the two known synthetic files. Exercise a separate mocked host in an empty, routed context.
const {journey,check,until,wait}=require('./RuntimeChecks.cjs');
const {fixture}=require('./RecordSession.cjs');

async function simulateHost(browser,provider,mark){
 const context=await browser.newContext({serviceWorkers:'block',viewport:{width:375,height:810}});
 const allowed='https://'+provider+'.example.test',form='https://forms.example.test',foreign='https://other.example.test';
 const blocked=[];
 try{
  await context.route('**/*',async route=>{
   const url=new URL(route.request().url());
   if(url.origin===form&&url.pathname==='/task/1'){
    return route.fulfill({contentType:'text/html',headers:{'Content-Security-Policy':"frame-ancestors "+allowed},
     body:'<!DOCTYPE html><title>Mock task</title><button id="open">Show details</button>'+
      '<script>const host='+JSON.stringify(allowed)+';document.querySelector("button").onclick=()=>parent.postMessage({key:1,action:"details"},host);'+
      'parent.postMessage({key:1,action:"ready"},host);</script>'});
   }
   if([allowed,foreign].includes(url.origin)&&url.pathname==='/intranet'){
    return route.fulfill({contentType:'text/html',body:'<!DOCTYPE html><meta name="viewport" content="width=device-width"><title>Mock portal</title>'+
     '<output>Waiting</output><script>addEventListener("message",e=>{if(e.origin==='+JSON.stringify(form)+
     '&&e.source===document.querySelector("iframe").contentWindow&&e.data.key===1&&["ready","details"].includes(e.data.action))'+
     'document.querySelector("output").textContent=e.data.action})</script>'+
     '<iframe title="Mock task" style="border:0;width:100%" src="'+form+'/task/1"></iframe>'});
   }
   if(url.pathname!=='/favicon.ico')blocked.push(url.origin);
   return route.abort();
  });
  const t=await context.newPage();
  t.setDefaultTimeout(4500);
  await t.goto(allowed+'/intranet');
  const status=()=>t.locator('output').innerText();
  await until(async()=>await status()==='ready','Mock frame or message missing');
  check(await t.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'Clipped mock host');
  await t.evaluate(()=>postMessage({key:1,action:'details'},location.origin));
  await wait(160);check(await status()==='ready','Mock host accepted an unrelated source');
  const child=t.frameLocator('iframe').getByRole('button',{name:'Show details'});
  await child.press('Enter');
  await until(async()=>await status()==='details','Mock deep link failed');
  await t.goto(foreign+'/intranet');
  check(await status()==='Waiting'&&await child.count()===0&&!blocked.length,'Expected denied mock embedding');
  mark('simulated '+provider+' host, keyboard message and denied origin',{externalNetwork:false});
 }finally{await context.close()}
}
journey(async state=>{
 const x=await fixture(state);
 const {step,mark,owner,peer,home,managed,filename,original,revised,title}=x;
 step('read both authenticated versions for simulation');
 const a=await managed();
 await a.click('ShowFiles');await a.seen(filename);await a.select(filename);
 const versions=[];
 for(const [index,content] of [original,revised].entries()){
  await a.input('txtFileVersion',String(index+1));
  await a.click('Fetch');
  await a.equals('lblFileMessage',filename+' (version '+(index+1)+') is ready.');
  versions.push(await a.download('filDownload',content,filename));
 }
 check(versions.length===2&&versions[0].sha256!==versions[1].sha256,'Expected distinct file versions');
 await a.t.close();
 mark('authenticated synthetic file digests',{versions});
 step('no record grant after work ended');
 const b=await home(peer);
 await b.input('txtFind',title);await b.click('Find');await wait(720);
 const empty=b.t.locator('.view').filter({has:b.t.getByText('Open a record',{exact:true})}).last();
 check(await empty.getByText('No items to display',{exact:true}).first().isVisible()&&
   !await b.has(filename)&&!await b.has(title),'Former reviewer retained the record');
 await b.t.close();mark('former reviewer record absent');
 for(const provider of ['sharepoint','custom']){
  step('simulated '+provider+' host');
  await simulateHost(owner.bridge,provider,mark);
 }
}).catch(()=>{console.error('Unable to start document simulation.');process.exitCode=1});
