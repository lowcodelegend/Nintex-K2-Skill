// Synthetic Meridian drafts only. Page origin and Form are checked before each write.
const assert=require("node:assert/strict");
module.exports=async function drafts(p,safe,mark,mutate,peer){
 const url=p.url(),box=q=>q.locator(".mdraft"),pick=q=>box(q).locator("select");
 const guard=async q=>assert(safe(q)&&q.url()===url&&await box(q).isVisible()&&!await q.locator('input[type=password],.popup.error-message:visible').count());
 const button=(q,name)=>box(q).getByRole("button",{name,exact:true});
 await box(p).waitFor();await guard(p);
 assert.equal(await p.locator("#meridian a").count(),6);
 assert.equal(await p.locator('[name="tblDebug"]:visible').count(),0);
 if(peer){
  assert.equal(await pick(p).locator("option").count(),1);
  assert.equal(await p.locator('[name$=".My claims"] tbody tr').filter({hasText:/Draft/i}).count(),0);
  mark("other account sees no drafts");
  return;
 }
 const line=async(q,price,edit=false)=>{
  await guard(q);
  await button(q,edit?"Edit line 1":"Add line").click();
  const dlg=box(q).getByRole("dialog");
  await dlg.getByLabel("Unit price").fill(price);
  await dlg.getByLabel("Field %").fill("75");
  if(!edit){
   await button(q,"Apply line").click();
   assert(await dlg.isVisible());
  }
  await dlg.getByLabel("Studio %").fill("25");
  await button(q,"Apply line").click();
  assert(!await dlg.isVisible());
 };
 const save=async q=>{
  await guard(q);mutate();await button(q,"Save all").click();
  await box(q).getByRole("status").filter({hasText:/Saved draft/}).waitFor({timeout:16000});
  return pick(q).inputValue();
 };
 const other=await p.context().newPage();other.setDefaultTimeout(8000);
 try{
  await other.goto(url,{waitUntil:"domcontentloaded"});await box(other).waitFor();
  await p.bringToFront();await line(p,"13.40");await line(p,"6.60");
  p.once("dialog",d=>d.dismiss());await button(p,"Refresh").click();
  assert.equal(await box(p).locator(".line").count(),2);
  const file=box(p).locator('input[type=file]');
  const upload=bytes=>file.setInputFiles({name:"synthetic.pdf",mimeType:"application/pdf",buffer:Buffer.from(bytes)});
  await upload("incorrect");await button(p,"Save all").click();
  await box(p).getByText("Cannot read a PDF header.").waitFor();
  await upload("%PDF-1.4\n%%EOF");
  const a=await save(p);
  assert.match(await box(p).getByRole("status").innerText(),/1 PDF pending/);
  await other.bringToFront();await line(other,"7.25");const b=await save(other);assert.notEqual(a,b);
  mark("two independent drafts, allocation, dirty guard and quarantine",{first:a,second:b});
  await pick(other).selectOption(a);await line(other,"10.10",true);
  await p.bringToFront();await line(p,"14.40",true);assert.equal(await save(p),a);
  await other.bringToFront();await guard(other);await button(other,"Save all").click();
  await other.getByText(/Reload or request access/).filter({visible:true}).first().waitFor();
  await box(other).getByRole("status").filter({hasText:/unconfirmed/}).waitFor({timeout:17000});
  await other.getByText("OK",{exact:true}).filter({visible:true}).last().click();
  other.once("dialog",d=>d.accept());await button(other,"Refresh").click();
  await box(other).getByText("Total 21.00",{exact:true}).waitFor();
  await pick(other).selectOption(b);await box(other).getByText("Total 7.25",{exact:true}).waitFor();
  mark("stale draft rejected, recovered winner and preserved second draft");
  await p.bringToFront();await p.setViewportSize({width:360,height:820});await p.waitForTimeout(600);
  await button(p,"Add line").focus();await p.keyboard.press("Enter");
  const dialog=box(p).getByRole("dialog");await dialog.waitFor();
  assert(await dialog.evaluate(d=>d.contains(document.activeElement)&&d.getBoundingClientRect().width<=innerWidth));
  await p.keyboard.press("Escape");assert(await button(p,"Add line").evaluate(b=>document.activeElement===b));
  assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1));
  mark("mobile modal focus, escape and reflow");
 }finally{if(!other.isClosed()&&safe(other))await other.close()}
};
