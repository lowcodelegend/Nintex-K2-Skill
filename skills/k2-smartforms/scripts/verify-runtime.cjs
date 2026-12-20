// Requires playwright-core and Edge. Never export storage state, trace, HAR or authentication pages.
const {chromium}=require("playwright-core");
const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const [,,manifest,mode="session",code,operation="inspect",output]=process.argv;
const input=JSON.parse(fs.readFileSync(manifest,"utf8").replace(/^\uFEFF/,""));
const root=new URL(input.verification.runtimeBaseUrl);
assert(root.protocol==="https:" && !root.username && !root.password && !root.search && !root.hash);
root.pathname=root.pathname.replace(/\/+$/,"")+"/";
if(root.pathname==="/")root.pathname="/Runtime/";
assert(["integrated","session"].includes(mode));
assert(["inspect","accessibility","interaction","quotation","basket","drafts","draft-isolation","case","schedule","measure","edit-detail","submit-resolve","resume-resolve","review-start","review-task","role-access","workspace-check","workspace-stage","workspace-revoke"].includes(operation));
const cases=!["inspect","accessibility","interaction"].includes(operation);
if(cases)assert(/^[A-Z]{3,4}$/.test(code)&&input.name===code+(["quotation","basket"].includes(operation)?".Quotations":(operation==="role-access"||operation==="drafts"||operation==="draft-isolation"||operation.startsWith("workspace-"))?".Claims":".ServiceCases"));
const forms=input.application.forms.map(f=>f.name);
const landing=name=>new URL("Form/"+encodeURIComponent(name)+"/",root);
const safe=p=>{
 const u=new URL(p.url());
 return u.origin===root.origin && u.pathname.toLowerCase().startsWith(root.pathname.toLowerCase());
};
const pause=ms=>new Promise(r=>setTimeout(r,ms));
const reported=[];
let step="connect",mutated=false;
const mark=(name,details={})=>{reported.push({name,...details});console.log(JSON.stringify(reported.at(-1)))};
async function ready(p) {
 let announced=false;
 for(let i=0;i<240;i++){
  if(p.isClosed())throw Error("Page closed");
  if(safe(p)){
   const state=await p.evaluate(()=>{
    if(document.querySelector("#kc-form-login,#kc-login,input[type=password],input[autocomplete=one-time-code]"))return "auth";
    if(document.querySelector("#ErrorPage500,.popup.error-message") || /Service Unavailable|HTTP Error 503/.test(document.title))return "error";
    return Array.from(document.querySelectorAll(".runtime-form .view,.runtime-form .formcontrol,.runtime-form .tab-box")).some(e=>e.getClientRects().length)?"ready":"loading";
   }).catch(()=>"loading");
   if(state==="error")throw Error("Runtime error");
   if(state==="ready"){await p.waitForTimeout(500);return;}
   if(state==="loading"){if(!announced&&i>35)throw Error("Runtime did not render");await pause(500);continue;}
  }
  if(mode==="integrated")throw Error("Interactive sign-in required");
  if(!announced){mark("Sign in directly in dedicated Edge. Waiting for Runtime.");announced=true;await p.bringToFront();}
  await pause(1000);
 }
 throw Error("Sign-in timeout");
}
async function verify(){
 let browser,p,task;
 try {
  let context;
  if(mode==="session"){
   const session=process.env.K2_TEST_SESSION||"attended-dev";
   assert(["attended-dev","attended-peer"].includes(session));
   const file=path.join(process.env.LOCALAPPDATA,"K2Skills","Sessions",session+".json");
   const s=JSON.parse(fs.readFileSync(file,"utf8").replace(/^\uFEFF/,""));
   assert.equal(s.runtimeOrigin,root.origin);
   assert(Number.isInteger(s.port)&&s.port>=1024&&s.port<=65535);
   assert.equal(path.resolve(s.profilePath).toLowerCase(),path.resolve(process.env.LOCALAPPDATA,"K2Skills","BrowserProfiles",session).toLowerCase());
   browser=await chromium.connectOverCDP("http://127.0.0.1:"+s.port,{timeout:5000});
   context=browser.contexts()[0];
   assert(context.pages().some(safe),"An attended Runtime tab must be open");
  }else{
   browser=await chromium.launch({channel:"msedge",headless:true});
   context=await browser.newContext();
  }
  p=await context.newPage();
  p.setDefaultTimeout(6000);
  const open=async name=>{
   step="open "+name;
   assert(forms.includes(name));
   const start=Date.now(),u=landing(name);
   await p.goto(u.href,{waitUntil:"domcontentloaded",timeout:45000});
   for(let retry=0;retry<12;retry++){
    if(!safe(p)||!await p.evaluate(()=>/is not a registered extender control/i.test(document.body?.innerText||"")))break;
    mark("Waiting for Runtime control registration",{retry:retry+1});await pause(30000);
    await p.goto(u.href,{waitUntil:"domcontentloaded",timeout:45000});
   }
   await ready(p);
   assert.equal(new URL(p.url()).pathname.toLowerCase(),u.pathname.toLowerCase());
   mark(step,{ms:Date.now()-start});
  };
  if(operation==="schedule"){
   const tag=code.toLowerCase()+"-case-gantt";
   const checks=require("./runtime-schedule.cjs");
   const assets=checks.watchAssets(p,root,tag);
   await open(code+".My Cases");
   step="check schedule resources, layout and rows";
   await p.getByText("Schedule",{exact:true}).filter({visible:true}).first().click();
   mark(step,await checks.checkSchedule(p,tag,assets));
   return;
  }
  if(operation.startsWith("workspace-")){
   const expected=process.argv.slice(6);
   const menu=input.application.views.find(v=>v.name===code+".My workspace").roleMenu;
   assert(expected.length&&expected.every(r=>Object.hasOwn(menu,r)));
   const name=code+".Workspace";
   const rootURL=landing(name).href;
   const field=()=>p.locator('[name="WorkspaceNote"]');
   const control=n=>p.locator('[name="'+n+'"]');
   const status=s=>p.getByText(s,{exact:true}).filter({visible:true}).first().waitFor();
   const checkMenu=async()=>{
    await control("btnRefreshAccess").waitFor();
    for(const key of Object.keys(menu))assert.equal(await control("btn"+key).isVisible(),expected.includes(key));
    assert.equal(await field().isEnabled(),expected.includes("Requester"));
    assert.equal(await control("btnSaveNote").isVisible(),expected.includes("Requester"));
    if(!expected.includes("Requester"))assert.equal(await field().inputValue(),"");
   };
   const staged="Synthetic pending change";
   if(operation==="workspace-revoke"){
    step="locate staged workspace";
    const pages=[];
    for(const page of context.pages()){
     if(page.url()===rootURL&&await page.evaluate(()=>window.k2WorkspaceTrial===true))pages.push(page);
    }
    assert(mode==="session"&&pages.length===1&&!expected.includes("Requester"));
    await p.close();p=pages[0];p.setDefaultTimeout(6000);
    assert.equal(await field().inputValue(),staged);
    step="check stale submission";mutated=true;
    await control("btnSaveNote").click();
    await status("Access changed. Note not saved.");
    await checkMenu();
    mark("stale write rejected and personal field cleared");
    await open(name);await checkMenu();mark("reopened permissions");
    return;
   }
   await open(name);step="check shared workspace";
   await checkMenu();mark(step,{roles:expected});
   if(operation==="workspace-stage"){
    assert(mode==="session"&&expected.includes("Requester"));
    const value=await field().inputValue();
    assert(!value||value==="Synthetic access test");
    step="save synthetic note";mutated=true;
    await field().fill("Synthetic access test");
    await control("btnSaveNote").click();await status("Personal note saved.");
    await p.reload({waitUntil:"domcontentloaded"});await ready(p);
    assert.equal(await field().inputValue(),"Synthetic access test");
    await field().fill(staged);await p.evaluate(()=>{window.k2WorkspaceTrial=true});
    mark("unsaved edit staged");p=null;return;
   }
   await control("btnRefreshAccess").click();await pause(700);await checkMenu();
   for(const role of expected){
    step="navigate "+role;
    await Promise.all([p.waitForURL(landing(menu[role]).href),control("btn"+role).click()]);
    await ready(p);mark(step);await open(name);await checkMenu();
   }
   return;
  }
  if(operation==="role-access"){
   const [role,unrestricted,samples]=process.argv.slice(6);
   const desks={Requester:["My expenses","My claims","CLAIM ID"],Reviewer:["Review expenses","Review queue","ROUTE"],
     Manager:["Expense totals","Stage totals","TOTAL AMOUNT"],Administrator:["Access report","Role counts","MEMBER COUNT"]};
   assert(Object.hasOwn(desks,role));
   const [page,view,heading]=desks[role];
   await open(code+"."+role+" home");
   const button=p.locator('[name="btnOpenForm"]:visible');
   await p.getByText(role,{exact:true}).filter({visible:true}).first().waitFor();
   for(const other of Object.keys(desks))if(other!==role)
    assert.equal(await p.getByText(other,{exact:true}).filter({visible:true}).count(),0);
   assert.equal(await button.innerText(),"Open "+page);
   step="navigate "+role;
   await Promise.all([p.waitForURL(landing(code+"."+page).href),button.click()]);
   await ready(p);
   const body=await p.locator("body").innerText();
   assert(body.toUpperCase().includes(heading)&&!body.includes("Role required"));
   if(role==="Requester"&&samples==="1")assert(/\b71[.,]00\b/.test(body)&&!/\b93[.,]00\b/.test(body));
   assert(!/\b(?:OWNER FQN|CALLER|FILE NAME)\b/i.test(body));
   if(role==="Manager"||role==="Administrator")assert(!/\b(?:CLAIM ID|REVISION)\b/i.test(body));
   if(role==="Manager"&&samples==="1")assert(/\b164[.,]00\b/.test(body));
   if(role==="Reviewer")assert(!/\b(?:DRAFT|OWNER)\b/.test(body.toUpperCase()));
   mark(step,{sampleIsolation:role==="Requester"&&samples==="1"});
   for(const [other,[target,list]] of Object.entries(desks)){
    if(other===role)continue;
    for(const [kind,title] of [["Form",target],["View",list],["Form",other+" home"]]){
     const name=code+"."+title;
     if(unrestricted==="1"&&title===other+" home")continue;
     step="deny "+kind+" "+name;
     const u=new URL(kind+"/"+encodeURIComponent(name)+"/",root);
     const response=await p.goto(u.href,{waitUntil:"domcontentloaded"});
     assert(safe(p)&&response&&p.url()===u.href);
     if(unrestricted==="1"){
      await p.getByText(/Role required/i).filter({visible:true}).first().waitFor();
      assert(!/\b(?:71|93)[.,]00\b/.test(await p.locator("body").innerText()));
     }else{
      await p.getByText(/you are authorized to run/i).filter({visible:true}).first().waitFor();
      const error=await p.locator("body").innerText();
      assert(error.includes(name)&&!await p.locator(".runtime-form:visible,.view:visible").count());
     }
     mark(step,{layer:unrestricted==="1"?"SQL":"K2",http:response.status()});
    }
   }
   return;
  }
  if(operation==="drafts"||operation==="draft-isolation"){
   assert(input.application.views.some(v=>v.batchEditor));
   await open(code+".My expenses");
   step="draft editor";
   await require("./runtime-drafts.cjs")(p,safe,(event,data)=>{mark(event,data);step="after "+event},()=>{mutated=true},operation==="draft-isolation");
   return;
  }
  if(operation==="basket"){
   assert(input.application.forms.some(f=>f.name===code+".Request"&&f.quoteBasket));
   await open(code+".Request");
   step="quote basket";
   await require("./runtime-basket.cjs")(p,safe,(event,data)=>{mark(event,data);step="after "+event},()=>{mutated=true});
   return;
  }
  if(operation==="quotation"){
    const name=code+".Request";
    await open(name);
    step="quotation verification";
    await require("./runtime-quotation.cjs")(p,()=>safe(p)&&new URL(p.url()).pathname.toLowerCase()===landing(name).pathname.toLowerCase(),mark,()=>{mutated=true});
    return;
  }
  if(operation==="interaction"){
    step="review interaction file";
    const client=require("./runtime-interaction.cjs");
    const contract=JSON.parse(fs.readFileSync(output,"utf8").replace(/^\uFEFF/,""));
    client.validate(contract);
    assert(forms.includes(contract.form));
    let preview;
    if(process.argv[7]){
      step="bind reviewed preview assets";
      const candidates=["style-profile-manifest.json","style/profile.json"].map(f=>path.join(path.dirname(manifest),f)).filter(f=>fs.existsSync(f));
      assert.equal(candidates.length,1,"Select a single deployed profile manifest.");
      const deployed=JSON.parse(fs.readFileSync(candidates[0],"utf8").replace(/^\uFEFF/,""));
      const attach=require("./runtime-preview.cjs").prepare(input,deployed,process.argv[7]);
      const expected=landing(contract.form).pathname.toLowerCase();
      preview=await attach(p,q=>safe(q)&&new URL(q.url()).pathname.toLowerCase()===expected);
    }
    await open(contract.form);
    if(preview){step="verify isolated preview";mark("local preview",preview())}
    step="client-only keyboard interaction";
    const target=landing(contract.form).pathname.toLowerCase();
    const result=await client.run(p,contract,q=>safe(q)&&new URL(q.url()).pathname.toLowerCase()===target);
    mark("interaction",result);
    if(!result.passed)process.exitCode=2;
    return;
  }
  if(operation==="accessibility"){
    const audit=require("./runtime-accessibility.cjs");
    let findings=0;
    assert(forms.length);
    for(const name of forms){
      await open(name);
      step="keyboard and automated checks";
      const target=landing(name).pathname.toLowerCase();
      const result=await audit(p,q=>safe(q)&&new URL(q.url()).pathname.toLowerCase()===target);
      mark("accessibility",{form:name,...result});
      findings+=result.violations.length+Number(result.overflow>1)+result.trace.filter(x=>x.hidden||x.clipped).length;
    }
    mark("accessibility findings",{findings});
    if(findings)process.exitCode=2;
    return;
  }
  if(!cases){for(const name of forms)await open(name);return;}
  if(operation==="measure"){
    const cdp=await context.newCDPSession(p);
    const counts=[];
    let responses=0;
    p.on("response",resp=>{const u=new URL(resp.url());if(u.origin===root.origin&&/ajaxcall\.ashx$/i.test(u.pathname))responses++});
    try{
      for(const disabled of [true,false,false]){
        await cdp.send("Network.setCacheDisabled",{cacheDisabled:disabled});
        for(const debug of [false,true]){
          step="measure intake";
          const url=landing(code+".Report a Case");
          if(debug)url.searchParams.set("showDebugTables","true");
          const start=Date.now(), before=responses;
          await p.goto(url.href,{waitUntil:"domcontentloaded",timeout:45000});
          if(!safe(p))throw Error("Reauthenticate before measuring");
          await p.locator('[name="Subject Text Box"]:visible').waitFor({timeout:18000});
          await p.locator("a.input-control:visible").filter({hasText:/Complaint|Incident|Service request/}).first().waitFor();
          const usable=Date.now()-start;
          await ready(p);
          const actual=await p.locator('[name="tblDebug"]:visible').count();
          assert.equal(actual,debug?3:0);
          const bytes=await p.evaluate(()=>performance.getEntriesByType("resource").filter(e=>new URL(e.name).origin===location.origin).reduce((acc,e)=>acc+e.transferSize,0));
          const ajax=responses-before;
          counts.push(ajax);
          mark(step,{cache:disabled?"disabled":"normal",debug,usable,ajax,sameOriginBytes:bytes});
        }
        assert.equal(counts.at(-1),counts.at(-2),"Unexpected AJAX from debug visibility");
      }
      await open(code+".Service Settings");
      const grid=p.locator(".view").last();
      const rows=grid.locator("tr:visible").filter({hasText:"Service request"});
      assert(await rows.count()>0);
      const before=responses;
      await grid.locator("a.collapse-vertical").first().click();await pause(600);
      assert.equal(await rows.count(),0);
      await grid.locator("a.expand-vertical").first().click();await pause(700);
      assert(await rows.count()>0);
      mark("collapse and expand",{ajax:responses-before});
      await open(code+".Report a Case");
      await p.setViewportSize({width:720,height:480});
      await p.evaluate(()=>document.body.style.zoom="200%");
      await pause(500);
      const reflow=await p.evaluate(()=>({viewport:innerWidth,width:document.documentElement.scrollWidth,clipped:[...document.querySelectorAll(".LabelWrap")].filter(n=>n.offsetWidth&&n.scrollWidth>n.clientWidth+2).length}));
      mark("200% CSS zoom",reflow);
      assert(reflow.width<=reflow.viewport+1 && reflow.clipped===0);
    }finally{await cdp.detach();}
    return;
  }
  const button=(page,label)=>page.getByText(label,{exact:true}).filter({visible:true}).last();
  if(operation==="edit-detail"){
    await open(code+".Case Desk");
    step="create a synthetic master and two details";
    const tab=i=>p.locator("ul.tab-box-tabs li a").nth(i);
    const field=name=>p.locator('[name="'+name+'"]');
    const key=field("CaseId Text Box");
    const subject="Runtime draft "+Date.now();
    await tab(1).click();await pause(500);
    assert(!/^\d+$/.test(await key.inputValue()),"Use an empty editor");
    await p.locator("a.dropdown:visible").last().click();await button(p,"Complaint").click();
    await field("Subject Text Box").fill(subject);
    await field("Details Text Area").fill("Synthetic replacement request for a damaged testing device.");
    await field("Remedy Text Area").fill("Replace the damaged equipment.");
    const add=p.getByText("Add",{exact:true}).filter({visible:true});
    assert.equal(await add.count(),2);
    await add.last().click();
    await field("Email Text Box").fill("qa@example.test");await p.keyboard.press("Enter");await pause(400);
    assert(await p.locator(".edit-template-row:visible .invalid:visible").count()>0);
    await field("ContactName Text Box").fill("Sample recipient");
    await p.keyboard.press("Enter");await pause(350);
    assert.equal(await p.locator(".edit-template-row:visible").count(),0);
    await add.first().click();
    const cells=p.locator("tr.edit-template-row:visible input");
    await cells.nth(1).waitFor();
    const start=Date.now();
    const day=i=>new Date(start+i*86400000).toISOString().slice(0,10);
    for(const [i,value] of ["Inspect shipment",day(1),day(3),"25"].entries()){
        await cells.nth(i+1).fill(value);await p.keyboard.press(i===3?"Enter":"Tab");await pause(250);
    }
    assert.equal(await p.locator(".edit-template-row:visible").count(),0);
    mark("planned draft",{subject});
    const save=async()=>{
      const started=Date.now();
      mutated=true;
      await button(p,"Save case").click();
      await button(p,"Case saved").waitFor({timeout:20000});
      await button(p,"OK").click();await pause(350);
      const id=await key.inputValue();assert(/^\d+$/.test(id));
      mark("aggregate save",{id,ms:Date.now()-started});
      return id;
    };
    const id=await save();
    const reopen=async name=>{
      step="read back "+name;
      await open(code+".Case Desk");
      const row=p.locator("tr:visible").filter({has:p.getByText(subject,{exact:true})});
      assert.equal(await row.count(),1);
      await row.locator("td").nth(1).click();
      await p.getByText(name,{exact:true}).filter({visible:true}).first().waitFor();
      assert.equal(await key.inputValue(),id);
      assert.equal(await p.getByText("Inspect shipment",{exact:true}).filter({visible:true}).count(),1);
    };
    await reopen("Sample recipient");
    await p.getByText("Sample recipient",{exact:true}).first().dblclick();
    await field("ContactName Text Box").fill("Updated recipient");await p.keyboard.press("Enter");await pause(500);
    assert.equal(await save(),id);
    await reopen("Updated recipient");
    mark("verified contact edit and activity",{id});
    return;
  }
  let key,unique;
  const decision=operation==="review-task"?process.argv[8]:"Resolve";
  if(operation.startsWith("review-")){
   const wf=JSON.parse(fs.readFileSync(path.join(path.dirname(manifest),"case-workflow.json"),"utf8").replace(/^\uFEFF/,"")).workflow;
   assert(wf.reviewCycle && wf.smartForms.form===code+".Report a Case" && wf.email.enabled===false);
   if(operation==="review-task")assert(["Advance","Return","Resubmit","Withdraw","Approve","Reject"].includes(decision));
  }
  if(operation==="review-start"){
   await open(code+".Report a Case");
   unique="Runtime test "+Date.now();mark("planned subject",{unique});
   await button(p,"Pre-fill").click();await button(p,"OK").click();
   await p.locator('[name="Subject Text Box"]').fill(unique);
   await p.locator("a.dropdown:visible").first().click();await button(p,"Incident").click();
   await ready(p);
   step="submit once";mutated=true;
   await button(p,"Submit case").click();
   await button(p,"Case submitted").waitFor({timeout:20000});
   key=await p.locator('[name="CaseId Text Box"]').inputValue();
   assert(/^[1-9]\d*$/.test(key));mark(step,{key,unique});return;
  }
  if(!["resume-resolve","review-task"].includes(operation)){
  await open(code+".Report a Case");
  step="intake layout";
  const subject=p.locator('[name="Subject Text Box"]');
  const visibleDebug=()=>p.locator('[name="tblDebug"]:visible').count();
  assert.equal(await p.locator('[name="tblDebug"]').count(),3);
  assert.equal(await visibleDebug(),0);
  for(const width of [360,768,1440]){
    await p.setViewportSize({width,height:960});await pause(440);
    await ready(p);
    assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1));
    assert(await subject.isVisible());
    if(output){
      const file=path.join(output,"intake-"+width+".png");
      fs.mkdirSync(output,{recursive:true});assert(!fs.existsSync(file));
      assert.equal(new URL(p.url()).pathname,landing(code+".Report a Case").pathname);
      assert(await subject.evaluate(el=>!el.value||el.value===el.defaultValue||el.value==="Type a value"));
      await p.locator(".runtime-form .view").filter({has:subject}).screenshot({path:file,timeout:5000});
    }
    mark("intake width",{width});
  }
  step="empty validation";
  // An invalid screen contract might save a record. Run on disposable fixtures only.
  await button(p,"Submit case").click();await pause(450);await ready(p);
  assert(await p.locator(".invalid:visible,[aria-invalid=true]:visible").count()>0);
  mark(step);
  step="prefill";
  await button(p,"Pre-fill").click();await button(p,"OK").click();await ready(p);
  assert.equal(await subject.inputValue(),"Damaged shipment");
  mark(step);
  const conditional=input.application.views.find(v=>v.name===code+".Case Intake")?.conditionalFields?.some(f=>f.target==="Remedy"&&f.requiredWhenVisible);
  const remedy=p.locator('[name="Remedy Text Area"]');
  if(conditional){
    step="conditional required";
    await p.locator("a.dropdown:visible").first().click();
    await button(p,"Complaint").click();
    await remedy.waitFor({state:"visible"});
    const original=await remedy.inputValue();
    assert(original.length>0);
    await remedy.fill("");
    await button(p,"Submit case").click();await pause(550);await ready(p);
    assert(await p.locator('.invalid:visible').filter({has:remedy}).count() || await remedy.evaluate(e=>e.classList.contains("invalid")));
    await remedy.fill(original);
    mark(step);
  }
  step="conditional guidance";
  await p.locator("a.dropdown:visible").first().click();
  await button(p,"Incident").click();
  await p.locator('[name="Incident guidance"]').waitFor({state:"visible"});
  assert.equal(await p.locator('[name="Complaint guidance"]:visible').count(),0);
  if(conditional){
    await remedy.waitFor({state:"hidden"});
    assert.equal(await p.locator('[name="Remedy Label"]:visible').count(),0);
    await p.locator("a.dropdown:visible").first().click();
    await button(p,"Complaint").click();
    await remedy.waitFor({state:"visible"});
    assert((await remedy.inputValue()).length>0);
  }
  mark(step);
  // Test read-only routes before the optional irreversible submission.
  await open(code+".Service Settings");await open(code+".Case Desk");
  const tabs=p.locator("ul.tab-box-tabs li a");
  await tabs.nth(1).press("Enter");await pause(500);
  const desk=input.application.forms.find(f=>f.name===code+".Case Desk");
  if(!desk.useStyleProfile){
    assert.equal(await p.locator('[data-k2-project-header]').count(),0);
    mark("native tab layout");
  }else{
  assert(await p.locator('[data-k2-project-header] [name="dlbApplicationTitle"]').isVisible());
  mark("shared header on secondary tab");
  }
  const scheduleChecks=require("./runtime-schedule.cjs"), scheduleTag=code.toLowerCase()+"-case-gantt";
  const scheduleAssets=scheduleChecks.watchAssets(p,root,scheduleTag);
  await open(code+".My Cases");
  const schedule=p.locator(scheduleTag);
  assert(await schedule.evaluate(e=>e.LoadOnVisible&&!e._loaded&&!e._busy));
  let calls=0;
  p.on("response",r=>{const u=new URL(r.url());if(u.origin===root.origin&&/ajaxcall\.ashx$/i.test(u.pathname))calls++;});
  await tabs.nth(1).click();
  await p.waitForFunction(tag=>document.querySelector(tag)?._loaded,code.toLowerCase()+"-case-gantt");
  const checkSchedule=async()=> {
    return (await scheduleChecks.checkSchedule(p,scheduleTag,scheduleAssets)).rendered;
  };
  const rendered=await checkSchedule();
  const first=calls;
  await tabs.nth(0).click();await pause(450);
  await tabs.nth(1).press("Enter");await pause(550);
  assert.equal(calls,first);
  await schedule.getByRole("button",{name:"Refresh schedule"}).click();await pause(850);
  await ready(p);
  assert.equal(calls,first+1);
  assert.equal(first,1);
  await checkSchedule();
  mark("schedule",{first,revisit:0,refresh:1,rendered});
  if(operation!=="submit-resolve")return;
  step="check worklist";
  await tabs.nth(2).click();await pause(1000);
  const matches=p.locator("span.text-underline:visible").filter({hasText:code+".Case Review"});
  assert.equal(await matches.count(),0,"Use an isolated fixture without matching open tasks");
  await open(code+".Report a Case");
  unique="Runtime test "+Date.now();mark("planned subject",{unique});
  await button(p,"Pre-fill").click();await button(p,"OK").click();
  if(conditional){
    await p.locator("a.dropdown:visible").first().click();await button(p,"Complaint").click();
    await remedy.fill("");
    await p.locator("a.dropdown:visible").first().click();await button(p,"Incident").click();
    await remedy.waitFor({state:"hidden"});
  }
  await subject.fill(unique);
  await ready(p);
  step="submit once";
  mutated=true;
  await button(p,"Submit case").click();
  await button(p,"Case submitted").waitFor({state:"visible",timeout:20000});
  await button(p,"OK").click();
  key=await p.locator('[name="CaseId Text Box"]').inputValue();
  assert(/^\d+$/.test(key));
  assert(await p.locator('[name="Create Button"]').evaluate(e=>e.classList.contains("disabled")));
  mark(step,{key});
  }else{
   [key,unique]=process.argv.slice(6);
   assert(/^\d+$/.test(key)&&/^Runtime test \d+$/.test(unique));
   mutated=true;
  }
  await open(code+".My Cases");
  const tabs=p.locator("ul.tab-box-tabs li a");
  const matches=p.locator("span.text-underline:visible").filter({hasText:code+".Case Review"});
  step="open matching task";
  for(let retry=0;retry<6;retry++){
   await tabs.last().click();
   if(await matches.first().waitFor({timeout:4000}).then(()=>true,()=>false))break;
   if(retry===5)throw Error("Task unavailable");
   await pause(1500);
   await open(code+".My Cases");
   step="open matching task";
  }
  // A K2 row may show the process name twice. Count distinct worklist rows.
  const rows=matches.locator("xpath=ancestor::tr[1]");
  if(operation==="review-task")assert.equal(await rows.count(),1,"Isolate a single task");
  const [opened]=await Promise.all([p.waitForEvent("popup",{timeout:15000}),matches.first().click()]);
  task=opened;
  await task.waitForLoadState("domcontentloaded");await ready(task);
  assert(safe(task)&&decodeURIComponent(new URL(task.url()).pathname.replace(/\+/g," ")).endsWith("/"+code+".Report a Case/"));
  assert.equal(await task.locator('[name="Subject Text Box"]').inputValue(),unique);
  assert.equal(await task.locator('[name="CaseId Text Box"]').inputValue(),key);
  assert.equal(await task.locator('[name="Create Button"]:visible,[name="btnPreFill"]:visible').count(),0);
  if(operation==="review-task"){
   for(const name of ["Subject Text Box","Details Text Area"])
    assert(await task.locator('[name="'+name+'"]').isDisabled(),"Request fields must be read-only");
  }
  task.setDefaultTimeout(5500);await task.bringToFront();await pause(1200);
  step="select decision";
  await task.locator("a.dropdown:visible").last().click();await pause(650);step="select "+decision;
  const resolve=task.locator('li a:visible').filter({hasText:new RegExp("^"+decision+"$")}).last();
  if(!await resolve.count()){
   await task.locator("a.dropdown:visible").last().click();await pause(500);
  }
  await resolve.click();
  await pause(400);
  assert(await task.locator('a.input-control').filter({hasText:decision}).count());
  step="submit decision";await button(task,"Submit").click();step="verify decision";
  await button(task,"Worklist item submitted successfully.").waitFor({timeout:20000});
  mark(step,{key,decision});
 }finally{
  if(task&&!task.isClosed()&&safe(task)&&(operation==='review-task'||reported.at(-1)?.name==='verify decision'))await task.close();
  if(p&&!p.isClosed()&&safe(p))await p.close();
  if(browser)await browser.close();
 }
}
verify().catch(()=>{console.error("Stopped at "+step+". "+(mutated?"Reconcile the saved item and workflow before retry.":"Check authentication, Runtime errors and screen contract."));process.exitCode=1;});
