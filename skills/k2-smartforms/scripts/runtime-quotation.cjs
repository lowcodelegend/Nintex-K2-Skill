// Only run on the disposable quotation recipe via Test-K2Runtime.ps1.
const assert=require("node:assert/strict");
module.exports=async function quote(p,authorized,mark,beforeWrite){
  const control=name=>p.locator('[name="'+name+'"]');
  const wait=ms=>p.waitForTimeout(ms);
  const guard=async()=>assert(authorized()&&!await p.locator('input[type=password],#kc-form-login,.popup.error-message:visible').count());
  const pick=async(index,label)=>{
    await guard();
    await p.locator("a.dropdown:visible").nth(index).click();
    await p.getByText(label,{exact:true}).filter({visible:true}).last().click();
    await wait(400);
  };
  const disabled=()=>p.locator("a.input-control:visible").nth(2).evaluate(e=>!!e.closest(".disabled"));
  const fill=async(name,value)=>{
    await guard();
    const input=control(name+" Text Box");
    await input.click();
    await p.keyboard.press("Control+a");await p.keyboard.press("Backspace");
    if(value)await p.keyboard.type(value,{delay:30});
    await p.keyboard.press("Tab");await wait(250);
  };
  const amount=async expected=>{
    const text=(await control("EstimatedTotal").innerText()).trim();
    assert(text.length && Number(text)===expected);
  };
  const section=async visible=>{
    for(const name of ["Mobile delivery Section Header","Mobile delivery Section Subtitle","DeliverySite Label",
      "DeliverySite Text Box","DeliveryNote Label","DeliveryNote Text Box"])
      assert.equal(await control(name).isVisible(),visible);
  };
  await section(false);
  assert(await disabled());
  await pick(1,"Monitor stand");
  await pick(2,"Adjustable height");
  await pick(0,"Mobile devices");
  assert(await disabled());
  await section(true);
  await pick(1,"Work phone");await pick(2,"Dual SIM");
  await pick(1,"Tablet computer");
  assert(!await p.getByText("Dual SIM",{exact:true}).filter({visible:true}).count());
  await pick(2,"Wi-Fi only");
  assert(!await control("VariantCode Lookup Status").isVisible());
  mark("three-level lookup and stale selection reset");
  await fill("Units","7");await fill("UnitCost","12.35");await amount(86.45);
  await fill("Units","");await amount(0);
  await fill("Units","3");await amount(37.05);
  mark("arithmetic after change, blank and re-entry");
  await guard();
  beforeWrite();
  await control("Create Button").click();
  await wait(450);
  assert(await control("DeliverySite Text Box").evaluate(e=>e.classList.contains("invalid")));
  await fill("DeliverySite","Synthetic site");
  await pick(0,"Desk equipment");await section(false);
  await pick(0,"Mobile devices");await section(true);
  assert.equal(await control("DeliverySite Text Box").inputValue(),"Synthetic site");
  await pick(1,"Tablet computer");await pick(2,"Wi-Fi only");
  await amount(37.05);
  mark("conditional requirement and explicit retention");
  for(const width of [360,1280]){
    await p.setViewportSize({width,height:940});
    await wait(450);
    await guard();
    const box=name=>control(name).boundingBox();
    const heading=await box("Equipment Section Header"),subtitle=await box("Equipment Section Subtitle");
    const output=await box("EstimatedTotal"),create=await box("Create Button");
    assert(heading&&subtitle&&output&&create);
    assert(heading.y+heading.height<=subtitle.y+1&&output.y+output.height<=create.y+1);
    assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1));
    mark("total before Create, separate subtitle, no horizontal overflow",{width});
  }
  await guard();
  await control("Create Button").click();
  await wait(900);
  await guard();
  assert.equal(await p.locator(".invalid:visible").count(),0);
  mark("Create clicked once after validation. Check SQL before retry.");
};
