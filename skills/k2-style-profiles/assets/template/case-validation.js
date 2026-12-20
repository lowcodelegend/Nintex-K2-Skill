/* k2style: designer-guard */
// English service intake. K2 still owns validation and submission.
(function () {
  "use strict";
  const html = document.documentElement;
  if (html.matches(".designer,[data-designer=true]") || window.__k2CaseValidation) return;
  if (!/\/Runtime\/(?:Runtime\/)?Form\/[A-Z]{3,4}\.Report a Case\/?$/i.test(decodeURI(location.pathname).replace(/\+/g, " "))) return;
  window.__k2CaseValidation = true;
  const owned = new Set();
  const visible = el => el.getClientRects().length && !el.closest('[hidden],[aria-hidden="true"],[inert]') &&
    getComputedStyle(el).visibility === "visible";
  let status, timer, queued=false;
  function synchronize() {
    queued=false;
    const invalid = [...document.querySelectorAll('.runtime-form input:not([type=hidden]),.runtime-form textarea,.runtime-form select')]
      .filter(el=>el.closest(".invalid") && !el.disabled && !el.readOnly && visible(el));
    for(const el of owned){
      if(!invalid.includes(el)){
        if(el.getAttribute("aria-invalid")==="true") el.removeAttribute("aria-invalid");
        owned.delete(el);
      }
    }
    for(const el of invalid){
      if(!el.hasAttribute("aria-invalid")){
        el.setAttribute("aria-invalid","true");
        owned.add(el);
      }
    }
    if(status?.textContent){
      const count=invalid.length;
      const message=count===0?"":count===1?"Check the highlighted field.":"Check the "+count+" highlighted fields.";
      if(status.textContent!==message) status.textContent=message;
    }
    return invalid;
  }
  function schedule(){
    if(!queued){ queued=true; requestAnimationFrame(synchronize); }
  }
  new MutationObserver(schedule).observe(html,{subtree:true,childList:true,attributes:true,
    attributeFilter:["class","hidden","aria-hidden","disabled"]});
  document.addEventListener("click",event=>{
    const button=event.target.closest?.('.runtime-form [name="Create Button"]');
    if(!button || html.matches(".designer,[data-designer=true]")) return;
    if(!status?.isConnected){
      status=document.createElement("div");
      status.className="k2-case-error-count";
      status.setAttribute("role","alert");
      status.setAttribute("aria-atomic","true");
      button.parentElement.insertBefore(status,button);
    }
    status.textContent="";
    clearTimeout(timer);
    timer=setTimeout(()=>{
      if(!button.isConnected || !visible(button) || [...document.querySelectorAll('dialog[open],[aria-modal="true"]')].some(visible)) return;
      const fields=synchronize();
      if(!fields.length) return;
      status.textContent=fields.length===1?"Check the highlighted field.":"Check the "+fields.length+" highlighted fields.";
      if(document.activeElement===button || document.activeElement===document.body) fields[0].focus();
    },140);
  },true);
  schedule();
})();
