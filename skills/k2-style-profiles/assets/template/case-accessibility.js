/* k2style: designer-guard */
(function () {
  "use strict";
  const html = document.documentElement;
  if (html.matches(".designer,[data-designer=true]") || window.__k2CaseLabels) return;
  const route = decodeURI(location.pathname).replace(/\+/g, " ");
  const page = /\/Runtime\/(?:Runtime\/)?Form\/([A-Z]{3,4})\.[^/]+\/?$/i.exec(route);
  if (!page) return;
  window.__k2CaseLabels = true;
  const prefix = page[1].toUpperCase() + ".";
  let queued = false;
  function update() {
    queued = false;
    if (html.matches(".designer,[data-designer=true]")) return;
    document.querySelectorAll(".runtime-form .quickSearch .filterTxt input.input-control, .runtime-form .grid-paging-control input.input-control").forEach(input => {
      if (input.hasAttribute("aria-label") || input.hasAttribute("aria-labelledby") ||
          input.labels?.length || input.title || input.type !== "text") return;
      const view = input.parentElement.closest("[name]")?.getAttribute("name");
      if (!view || !view.startsWith(prefix)) return;
      const title = view.slice(prefix.length);
      if (!/^[\w -]{1,64}$/.test(title)) return;
      const label = input.closest(".filterTxt") ? "Search " + title : "Page number for " + title;
      input.setAttribute("aria-label", label);
    });
  }
  new MutationObserver(() => {
    if (!queued) { queued = true; requestAnimationFrame(update); }
  }).observe(html, {childList:true,subtree:true});
  update();
})();
