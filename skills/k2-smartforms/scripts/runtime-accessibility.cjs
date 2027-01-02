// In-memory only. The result holds axe rule IDs, counts and focus positions. No DOM, URLs, values or identities.
const assert=require("node:assert/strict");
const axe=require("axe-core");
module.exports=async function audit(page,authorized){
  async function guard(){
    assert(authorized(page) && await page.evaluate(()=>!!document.querySelector(".runtime-form") &&
      !document.querySelector("#kc-form-login,input[type=password],input[autocomplete=one-time-code]")));
  }
  await guard();
  await page.evaluate(axe.source);
  const summary=await page.evaluate(async()=>{
    const result=await window.axe.run(document,{iframes:false,runOnly:{type:"rule",values:[
      "button-name","link-name","label","select-name","aria-input-field-name","aria-command-name",
      "aria-hidden-focus","color-contrast","tabindex","image-alt","aria-required-attr","aria-valid-attr-value"
    ]}});
    const counts=items=>items.map(x=>({rule:x.id,count:x.nodes.length}));
    return {violations:counts(result.violations),review:counts(result.incomplete),passed:result.passes.map(x=>x.id),
      overflow:Math.max(0,document.documentElement.scrollWidth-innerWidth)};
  });
  const trace=[];
  let repeated=false;
  for(let i=0;i<40;i++){
    await guard();
    await page.keyboard.press("Tab");
    await guard();
    const info=await page.evaluate(()=>{
      const el=document.activeElement;
      if(!el||el===document.body)return null;
      const rect=el.getBoundingClientRect();
      return {position:Array.from(document.querySelectorAll("*")).indexOf(el),
        type:el.localName,hidden:!!el.closest('[aria-hidden="true"],[inert]')||!rect.width||!rect.height,
        clipped:rect.bottom<=0||rect.right<=0||rect.left>=innerWidth||rect.top>=innerHeight};
    });
    if(!info)break;
    if(trace.some(x=>x.position===info.position)){repeated=true;break}
    trace.push(info);
  }
  return {...summary,trace,repeated,limit:trace.length===40};
};
