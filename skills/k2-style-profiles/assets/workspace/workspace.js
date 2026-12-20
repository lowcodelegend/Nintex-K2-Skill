/* k2style: designer-guard */
(function () {
  "use strict";
  var html = document.documentElement;
  var match = /^\/Runtime\/(?:Runtime\/)?Form\/__CODE__\.(Home|Setup|Schedule|Task|Filters|Corrections|Details|Insights)\/?$/i.exec(location.pathname);
  if (!match || html.matches(".designer,[data-designer=true]") || window.self !== window.top) return;
  var application = "__CODE__";
  var key = "k2Workspace" + application;
  if (Object.prototype.hasOwnProperty.call(window, key)) return;
  Object.defineProperty(window, key, { value: true });
  var stop = Date.now() + 20000;
  function start() {
    if (html.matches(".designer,[data-designer=true]")) return;
    var forms = document.querySelectorAll(".runtime-content > .runtime-form");
    if (forms.length !== 1) {
      if (Date.now() < stop) setTimeout(start, 100);
      return;
    }
    var form = forms[0], queued = false, observer;
    // K2 can measure hidden SVG bars against the previous viewport. Redraw once
    // after the Home chart becomes visible again, never on every DOM mutation.
    var watched, hidden = false, repaint;
    var chartObserver = window.ResizeObserver && new ResizeObserver(function (entries) {
      for (var entry of entries) {
        if (entry.target !== watched) continue;
        if (!entry.contentRect.width) { hidden = true; continue; }
        if (!hidden) continue;
        hidden = false;
        cancelAnimationFrame(repaint);
        repaint = requestAnimationFrame(function () {
          if (watched && watched.isConnected && watched.offsetWidth && !html.matches(".designer,[data-designer=true]"))
            window.dispatchEvent(new Event("resize"));
        });
      }
    });
    function apply() {
      queued = false;
      if (!form.isConnected || html.matches(".designer,[data-designer=true]")) {
        observer.disconnect();
        return;
      }
      // K2 may leave a one-pixel read-only download helper at its former
      // desktop position after a tab change. Never reposition an active upload.
      for (var panel of form.querySelectorAll('.file-wrapper[name="filDownload"],.file-wrapper[name="filReviewDownload"]')) {
        if (panel.offsetWidth || !panel.id.endsWith("_FilePanel")) continue;
        var helper = document.getElementById(panel.id.slice(0, -10) + "_form");
        if (helper && helper.matches("body > form.file-input") && helper.offsetWidth === 1 &&
            helper.getBoundingClientRect().right > document.documentElement.clientWidth)
          helper.style.left = "0px";
      }
      var title = form.querySelector('[name="dlbApplicationTitle"]');
      if (!title) return;
      var header = title.closest(".view");
      if (!header || header.querySelector('input:not([type=hidden]),button,select,textarea,a[href]:not(.collapse-vertical):not([name^="Go to "])')) return;
      var links = header.querySelectorAll('a[name^="Go to "]');
      for (var link of links) {
        if (link.getAttribute("name") === "Go to " + application + "." + match[1]) link.setAttribute("aria-current", "page");
      }
      var box = form.querySelector(".tab-box.form-tabs");
      if (!links.length && box && box.contains(header) && !form.querySelector("#k2sp-tab-sidebar")) {
        var strip = box.querySelector(":scope > .tab-box-tabs");
        var row = header.closest(".row");
        if (strip && strip.children.length > 1 && row && row.querySelectorAll(".view").length === 1) {
          row.setAttribute("data-k2-header-origin", application);
          box.before(header);
        }
      }
      header.setAttribute("data-k2-project-header", application);
      // The native panel remains the fallback. Never use the displayed identity as an authority.
      var identity = form.querySelector('[name="lblSession"],[name="outSession"],[name="lblSetupSession"],[name="lblScheduleSession"],[name="lblReportSession"]');
      if (identity && header.querySelector(".innerpanel")) {
        var user = header.querySelector("[data-k2-identity]");
        if (!user) {
          user = document.createElement("div");
          user.setAttribute("data-k2-identity", application);
          header.querySelector(".innerpanel").appendChild(user);
        }
        var current = identity.textContent.trim();
        if (user.textContent !== current) user.textContent = current;
        var sourceRow = identity.closest(".editor-cell, .editor-row");
        if (sourceRow && !sourceRow.querySelector("input,textarea,a,button,select") && current)
          sourceRow.setAttribute("data-k2-identity-source", application);
        else if (sourceRow) sourceRow.removeAttribute("data-k2-identity-source");
      }
      if (!title.hasAttribute("role")) { title.setAttribute("role", "heading"); title.setAttribute("aria-level", "1"); }
      var home = form.querySelector('[name="btnNew"],[name="List Search Button"]')?.closest(".form");
      if (home && home.querySelector(".GenericChartContainer")) {
        var plot = home.querySelector(".GenericChartContainer");
        if (chartObserver && watched !== plot) {
          chartObserver.disconnect();
          watched = plot;
          chartObserver.observe(plot);
        }
        var chart = plot.closest(".row");
        if (chart && chart.parentElement === home && chart.nextElementSibling?.querySelector(".grid,.GenericChartContainer")) {
          chart.setAttribute("data-k2-summary", "chart");
          chart.nextElementSibling.setAttribute("data-k2-summary", chart.nextElementSibling.querySelector(".GenericChartContainer") ? "chart" : "filters");
          home.setAttribute("data-k2-home", application);
        }
      }
      if (match[1].toLowerCase() === "insights") {
        var fields = ["ClaimCount","ApprovedCount","TotalAmount","ApprovedAmount"];
        var measures = form.querySelector('[name="dlbClaimCount"]')?.closest(".Grid-Layout");
        if (measures && measures.matches(".root-table") &&
            fields.every(function (k) {
              return measures.querySelector(':scope > .editor-cell > [name="lbl'+k+'"]') &&
                     measures.querySelector(':scope > .editor-cell > [name="dlb'+k+'"]');
            })) {
          fields.forEach(function (k, i) {
            var label = measures.querySelector('[name="lbl'+k+'"]');
            var value = measures.querySelector('[name="dlb'+k+'"]');
            label.parentElement.setAttribute("data-k2-metric", "title"+i);
            value.parentElement.setAttribute("data-k2-metric", "value"+i);
            if (label.id && !value.hasAttribute("aria-labelledby")) value.setAttribute("aria-labelledby", label.id);
          });
          measures.setAttribute("data-k2-figures", application);
        }
        var amounts = form.querySelector(".DynamicChartContainer");
        if (amounts) amounts.setAttribute("data-k2-amounts", application);
      }
      for (var output of form.querySelectorAll('[name="lblMessage"],[name="lblPlanMessage"],[name="lblDecisionStatus"],[name="lblFileMessage"],[name="lblCommentMessage"]')) {
        if (!output.hasAttribute("aria-live")) output.setAttribute("aria-live", "polite");
      }
      form.setAttribute("data-k2-workspace", application);
    }
    function queue() { if (!queued) { queued = true; requestAnimationFrame(apply); } }
    window.addEventListener("resize", queue);
    observer = new MutationObserver(queue);
    observer.observe(form, { childList: true, subtree: true });
    window.addEventListener("pagehide", function () { window.removeEventListener("resize", queue); observer.disconnect(); if (chartObserver) chartObserver.disconnect(); cancelAnimationFrame(repaint); }, { once: true });
    queue();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start, { once: true });
  else start();
}());
