// Offline contract harness. Headless Edge, no network or saved credentials.
const {chromium}=require("playwright-core"),fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
const asset=n=>fs.readFileSync(path.join(__dirname,"../assets/meridian",n),"utf8");
const url="https://example.invalid/Runtime/Form/XXX.My%20expenses/";
(async()=>{
 const browser=await chromium.launch({channel:"msedge",headless:true});
 try{
 const ctx=await browser.newContext({viewport:{width:960,height:850}});
 const rows=[];
 await ctx.exposeFunction("fixture",cmd=>{
   if(!cmd)return {stamp:1,drafts:rows};
   const {id,rev,items,encoded,token}=JSON.parse(cmd);
   if(id&&rows[id-1].rev!==rev)return null;
   const key=id||rows.length+1;
   rows[key-1]={id:key,rev:rev+1,items,amount:items.reduce((a,i)=>a+i.quantity*i.price,0),pending:encoded?1:rows[key-1]?.pending||0};
   return {ack:token,saved:key,drafts:rows};
 });
 await ctx.route("**/*",route=>route.fulfill({contentType:"text/html",body:`<!doctype html><html lang="en"><title>Test</title><style>${asset("shell.css")}</style>
  <div class="runtime-form"><div name="XXX.Draft editor"><div class="root-table"><textarea></textarea><textarea></textarea><button>Save batch</button><button>Refresh drafts</button></div></div></div>
  <script>const [state,cmd]=document.querySelectorAll("textarea");
   const read=async value=>{const data=await fixture(value);
     if(value&&data){const previous=state.value;state.value=JSON.stringify({...data,ack:"old-reply"});await new Promise(r=>setTimeout(r,400));
      if(!document.querySelector(".mdraft .primary").disabled)throw Error("Unmatched acknowledgement unlocked pending edit");
      if(!previous)throw Error("Lost original state");}if(!data){
     const message=document.createElement("div");message.className="popup error-message";message.innerHTML="Reload or request access<button onclick='this.parentElement.remove()'>OK</button>";document.body.append(message);return}
     state.value=JSON.stringify(data)};
   read();const [save,refresh]=document.querySelectorAll("button");save.onclick=()=>read(cmd.value);refresh.onclick=()=>read();</script>
   <script>${asset("shell.js")}</script><script>${asset("editor.js")}</script></html>`}));
 const p=await ctx.newPage();const errors=[];ctx.on("weberror",e=>errors.push(e.error().name));p.setDefaultTimeout(4500);await p.goto(url);
 await require("../../k2-smartforms/scripts/runtime-drafts.cjs")(p,q=>q.url()===url,console.log,()=>{},false);
 assert.equal(rows.length,2);assert.deepEqual(errors,[]);
 await p.evaluate(require("axe-core").source);
 const rules=await p.evaluate(async()=> (await axe.run(document.querySelector(".mdraft"),{runOnly:{type:"rule",values:["label","button-name","color-contrast","select-name","aria-valid-attr-value","aria-hidden-focus"]}})).violations.map(v=>v.id));
 assert.deepEqual(rules,[]);console.log("PASS mismatched reply ignored and six scoped axe rules");
 const designer=await ctx.newPage();await designer.goto(url.replace("/Runtime/","/Designer/"));await designer.waitForTimeout(500);
 assert.equal(await designer.locator("#meridian,.mdraft").count(),0);
 console.log("PASS offline Designer isolation");
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
