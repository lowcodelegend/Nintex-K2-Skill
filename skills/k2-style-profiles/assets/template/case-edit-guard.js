/* k2style: designer-guard
 * Only the service-case Register and Case file layout uses these selectors.
 * Native validation and the backend remain authoritative. */
(function () {
  "use strict";
  const route = decodeURI(location.pathname).replace(/\+/g, " ");
  const match = /\/Runtime\/(?:Runtime\/)?Form\/([A-Z]{3,4})\.Case Desk\/?$/i.exec(route);
  if (!match || document.documentElement.matches(".designer,[data-designer=true]") || window.__caseEditGuard) return;
  const code = match[1].toUpperCase();
  const scope = suffix => '.runtime-form [name="' + code + '.' + suffix + '"]';
  const editor = ["Case Editor", "Contact Rows", "Activity Rows"].map(scope).join(",");
  const register = scope("Case Register");
  if (!document.querySelector(register) && document.readyState === "complete") return;
  window.__caseEditGuard = true;
  let dirty = false, pending = false;
  const mark = () => {dirty = true; pending = false;};
  document.addEventListener("input", e => {
    if (e.isTrusted && e.target.closest(editor)) mark();
  }, true);
  document.addEventListener("change", e => {
    if (e.isTrusted && e.target.closest(editor)) mark();
  }, true);
  const protect = e => {
    const node = e.target;
    if (!(node instanceof Element)) return;
    if (node.closest(editor) && node.closest('a.dropdown, a.input-control, [name="Add ToolBar Button"], [name="Delete ToolBar Button"]')) mark();
    if (node.closest('.runtime-form [name="btnSave"]')) pending = dirty;
    if (!dirty || !node.closest(register) || !node.closest("tr:has(td)")) return;
    if (!window.confirm("Discard unsaved changes and open this case?")) {
      e.preventDefault(); e.stopImmediatePropagation();
    } else {
      dirty = false; pending = false;
    }
  };
  window.addEventListener("click", protect, true);
  window.addEventListener("keydown", e => {
    if (e.key === "Enter" || e.key === " ") protect(e);
  }, true);
  window.addEventListener("beforeunload", e => {
    if (dirty) {e.preventDefault(); e.returnValue = "";}
  });
  new MutationObserver(() => {
    if (!pending) return;
    const saved = [...document.querySelectorAll(".popup")].some(el =>
      el.getClientRects().length && el.innerText.includes("The case, activities and contacts were saved."));
    if (saved && !document.querySelector(".runtime-form .invalid")) dirty = pending = false;
  }).observe(document.documentElement, {subtree:true,childList:true});
}());
