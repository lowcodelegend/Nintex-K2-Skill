/* k2style: designer-guard */
(function(){
 "use strict";
 const path=decodeURI(location.pathname).replace(/\+/g," ");
 const match=path.match(/^(.*?\/Runtime\/(?:Runtime\/)?Form\/)((?:XXS|XXQ|XXX)\.[^/]+)\/?$/i);
 if(!match || /\/designer\//i.test(path) || document.documentElement.matches(".designer,[data-designer=true]"))return;
 function mount(){
  const form=document.querySelector(".runtime-form");
  if(!form)return;
  const note=form.querySelector('[name="WorkspaceNote"]');
  if(note && !note.hasAttribute("aria-label") && !note.hasAttribute("aria-labelledby")){
    note.setAttribute("aria-label","Personal note");note.setAttribute("placeholder","Personal note");
  }
  if(document.getElementById("meridian"))return;
  const nav=document.createElement("nav");nav.id="meridian";nav.setAttribute("aria-label","Meridian operations");
  const brand=document.createElement("strong");brand.textContent="Meridian";nav.append(brand);
  for(const [title,route] of [["New case","XXS.Report a Case"],["My cases","XXS.My Cases"],["Service desk","XXS.Case Desk"],["Quotation","XXQ.Request"],["Expenses","XXX.Workspace"],["Settings","XXS.Service Settings"]]){
   const link=document.createElement("a");link.textContent=title;
   link.href=match[1]+encodeURIComponent(route)+"/";
   if(route.toLowerCase()===match[2].toLowerCase() || (title==="Expenses" && /^XXX\./i.test(match[2])))link.setAttribute("aria-current","page");
   nav.append(link);
  }
  form.prepend(nav);
 }
 const watch=new MutationObserver(mount);
 watch.observe(document.documentElement,{childList:true,subtree:true});mount();
}());
