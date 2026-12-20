/* k2style: designer-guard */
(function () {
  "use strict";
  var html = document.documentElement;
  if (!/\/Runtime\/(Runtime\/)?Form\//i.test(location.pathname) ||
      /\/Designer(\/|$)/i.test(location.pathname) || html.matches(".designer,[data-designer=true]") ||
      window.__k2ProjectHeaderV1) return;
  window.__k2ProjectHeaderV1 = true;
  var pending = false;
  function place() {
    pending = false;
    if (html.matches(".designer,[data-designer=true]")) return;
    var boxes = document.querySelectorAll(".runtime-form .tab-box.form-tabs");
    if (boxes.length !== 1) return;
    var box = boxes[0], strip = box.querySelector(":scope > ul.tab-box-tabs");
    if (!strip || strip.children.length < 2 || document.querySelector("#k2sp-tab-sidebar")) return;
    var candidates = box.querySelectorAll('[name="dlbApplicationTitle"],[data-control-name="dlbApplicationTitle"]');
    if (candidates.length !== 1) return;
    var header = candidates[0].closest(".view");
    if (!header || !box.contains(header) || header.contains(strip) || header.querySelector("input:not([type=hidden]),button,select,textarea,a[href]:not(.collapse-vertical)")) return;
    var previous = box.previousElementSibling;
    if (previous && previous.hasAttribute("data-k2-project-header")) previous.remove();
    header.setAttribute("data-k2-project-header", "1");
    box.before(header);
  }
  function schedule() {
    if (!pending) { pending = true; requestAnimationFrame(place); }
  }
  new MutationObserver(schedule).observe(html, {childList:true, subtree:true});
  schedule();
}());
