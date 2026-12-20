/* k2style: designer-guard */
(function(){
 "use strict";
 if(!/\/Runtime\/(?:Runtime\/)?Form\/[a-z]{3,4}\.My expenses\/?$/i.test(decodeURI(location.pathname).replace(/\+/g," ")) ||
    document.documentElement.matches(".designer,[data-designer=true]") || window.__meridianDraft)return;
 window.__meridianDraft=true;
 const timer=setInterval(()=>{
  const host=document.querySelector('.runtime-form [name$=".Draft editor"]');
  if(!host)return;
  const [state,command]=host.querySelectorAll("textarea");
  const find=t=>[...host.querySelectorAll("a,button")].find(e=>e.textContent.trim()===t);
  const save=find("Save batch"),refresh=find("Refresh drafts");
  if(!state || !command || !save || !refresh || !state.value)return;
  let data;
  try{data=JSON.parse(state.value)}catch{return}
  if(!Array.isArray(data.drafts))return;
  clearInterval(timer);
  const box=document.createElement("section");box.className="mdraft";box.setAttribute("aria-label","Expense drafts");
  box.innerHTML='<h2>Expense drafts</h2><div class="actions"><select aria-label="Choose draft"></select><button type="button">Refresh</button></div><div class="items"></div><div class="actions"><button type="button">Add line</button><strong></strong></div><label>Receipt PDF · up to 32 KiB · quarantine only <input type="file" accept=".pdf"></label><div class="actions"><button class="primary" type="button">Save all</button><span role="status" aria-live="polite"></span></div><dialog aria-label="Expense line"><h2>Expense line</h2><p>Allocate 100% across cost centres.</p></dialog>';
  const content=state.closest(".root-table");
  if(!content)return;
  content.before(box);
  for(const el of [state,command,save,refresh]) (el.closest("tr,.editor-cell") || el).style.setProperty("display","none","important");
  const get=s=>box.querySelector(s),picker=get("select"),list=get(".items"),status=get("[role=status]"),pdf=get("input"),dialog=get("dialog");
  const [reload,add,commit]=box.querySelectorAll("button");
  const centres=["Field","Studio","Support"],money=n=>n.toFixed(2);
  let draft,dirty=false,busy=false,last=state.value,waiting,modalDirty=false,uncertain=false;
  const say=t=>status.textContent=t;
  const mark=()=>{dirty=true;say("Unsaved changes")};
  const discard=()=>!dirty || confirm("Discard unsaved changes?");
  window.addEventListener("beforeunload",e=>{if(dirty || busy || modalDirty){e.preventDefault();e.returnValue=""}});
  function open(id){
   draft=structuredClone(data.drafts.find(d=>d.id===id) || {id:0,rev:0,items:[],pending:0});
   picker.replaceChildren(new Option("New draft","0"),...data.drafts.map(d=>new Option("Draft "+d.id+" · v"+d.rev+" · "+money(d.amount),d.id)));
   picker.value=String(draft.id);dirty=false;pdf.value="";uncertain=false;waiting=null;
   say(draft.pending?draft.pending+" PDF pending clearance":"");render();
  }
  function render(){
   list.replaceChildren();
   let total=0;
   draft.items.forEach((item,i)=>{
    const row=document.createElement("div");row.className="actions line";
    const label=document.createElement("span");total+=item.quantity*Math.round(item.price*100);
    label.textContent=item.quantity+" × "+money(item.price)+" · "+item.splits.map(s=>s.centre+" "+s.share+"%").join(", ");
    row.append(label);
    for(const t of ["Edit","Remove"]){
     const b=document.createElement("button");b.type="button";b.textContent=t;b.setAttribute("aria-label",t+" line "+(i+1));
     b.onclick=()=>{if(t==="Edit")edit(i);else{draft.items.splice(i,1);mark();render();add.focus()}};
     row.append(b);
    }
    list.append(row);
   });
   get("strong").textContent="Total "+money(total/100);
   for(const e of box.querySelectorAll("select,input,button"))e.disabled=busy || (uncertain && e!==reload);
   commit.disabled=busy || uncertain || !dirty || !draft.items.length;
   add.disabled=busy || uncertain || draft.items.length>=25;
  }
  function edit(i){
   const old=draft.items[i],fields=[];
   dialog.querySelectorAll("label,div").forEach(el=>el.remove());
   for(const [name,value,max,step] of [["Quantity",old?.quantity??1,10000,1],["Unit price",old?.price??0,9999999999,.01],...centres.map((c,k)=>[c+" %",old?old.splits.find(s=>s.centre===c)?.share??0:k?0:100,100,1])]){
    const label=document.createElement("label"),input=document.createElement("input");
    label.textContent=name;Object.assign(input,{type:"number",min:name.endsWith("%")?0:step,max,step,required:true,value});
    input.oninput=()=>{modalDirty=true;fields[2].setCustomValidity("")};
    fields.push(input);label.append(input);dialog.append(label);
   }
   const bar=document.createElement("div");bar.className="actions";
   bar.innerHTML='<button type="button" class="primary">Apply line</button><button type="button">Cancel</button>';dialog.append(bar);
   bar.lastChild.onclick=()=>dialog.close();
   bar.firstChild.onclick=()=>{
    if(!fields.every(f=>f.reportValidity()))return;
    const [quantity,price,...shares]=fields.map(f=>f.valueAsNumber);
    if(shares.reduce((a,b)=>a+b)!==100){fields[2].setCustomValidity("Shares must add to 100%.");fields[2].reportValidity();return}
    draft.items[i]={uid:old?.uid??crypto.randomUUID(),quantity,price,splits:centres.map((centre,k)=>({centre,share:shares[k]})).filter(s=>s.share)};
    dialog.close();mark();render();add.focus();
   };
   dialog.onclose=()=>{modalDirty=false};
   dialog.showModal();fields[0].focus();
  }
  picker.onchange=()=>{if(discard())open(Number(picker.value));else picker.value=String(draft.id)};
  add.onclick=()=>edit(draft.items.length);
  pdf.onchange=()=>{mark();render()};
  const monitor=()=>{
   busy=true;render();say("Working…");
   const start=Date.now();
   const poll=setInterval(()=>{
    if(!host.isConnected){clearInterval(poll);return}
    if(last!==state.value){
     let fresh;try{fresh=JSON.parse(state.value)}catch{return}
     if(!Array.isArray(fresh.drafts) || (waiting?fresh.ack!==waiting:!!fresh.ack)){last=state.value;return}
     last=state.value;clearInterval(poll);data=fresh;busy=false;
     const saved=waiting;open(fresh.saved??draft.id);
     host.closest(".runtime-form")?.querySelector('[name$=".My claims"] a.refresh')?.click();
     command.value="";
     if(saved)say("Saved draft "+draft.id+" · v"+draft.rev+(draft.pending?" · "+draft.pending+" PDF pending clearance":""));
    }else if(Date.now()-start>15000 || document.querySelector(".popup.error-message")){
     clearInterval(poll);busy=false;uncertain=true;render();say("Save or refresh unconfirmed. Refresh to reconcile before editing.");
    }
   },150);
  };
  reload.onclick=()=>{if(discard()){waiting=null;monitor();refresh.click()}};
  commit.onclick=async()=>{
   const file=pdf.files[0],payload={id:draft.id,rev:draft.rev,items:draft.items,token:crypto.randomUUID()};
   if(file){
    if(file.size>32768 || !/^[a-z0-9 ._-]{1,96}\.pdf$/i.test(file.name)){say("Choose a small PDF with a simple name.");return}
    busy=true;render();
    try{
     const bytes=new Uint8Array(await file.arrayBuffer());
     if(String.fromCharCode(...bytes.slice(0,5))!=="%PDF-")throw Error();
     payload.encoded=btoa(String.fromCharCode(...bytes));payload.filename=file.name;
    }catch{busy=false;render();say("Cannot read a PDF header.");return}
   }
   waiting=payload.token;command.value=JSON.stringify(payload);
   for(const name of ["input","change"])command.dispatchEvent(new Event(name,{bubbles:true}));
   monitor();save.click();
  };
  open(0);
 },250);
 setTimeout(()=>clearInterval(timer),60000);
}());
