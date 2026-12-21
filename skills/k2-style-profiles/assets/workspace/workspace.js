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
    /* presentation module */
    // K2 can still activate a tab carrying its own disabled class.
    // Limit this enhancement to the generated record workspace.
    function syncCaseTabs() {
      var state = form.querySelector('[name="dlbHasRecord"]');
      if (!state) return;
      var locked = !/^(true|1)$/i.test(state.textContent.trim());
      form.querySelectorAll(".tab-box.form-tabs > .tab-box-tabs a.tab").forEach(function (tab) {
        var label = tab.querySelector(".tab-text");
        if (!label || !/^(Documents|Lines|History|Progress|People)$/.test(tab.dataset.originalTab || label.textContent.trim())) return;
        if (locked && !tab.hasAttribute("data-case-locked")) {
          tab.dataset.caseLocked = JSON.stringify(["tabindex","aria-disabled","title"].map(function (k) { return tab.getAttribute(k); }));
          tab.setAttribute("aria-disabled","true");
          tab.setAttribute("tabindex","-1");
          tab.title = "Open or save a record first";
        } else if (!locked && tab.hasAttribute("data-case-locked")) {
          var previous = JSON.parse(tab.dataset.caseLocked);
          ["tabindex","aria-disabled","title"].forEach(function (k,i) {
            if (previous[i] === null) tab.removeAttribute(k);
            else tab.setAttribute(k,previous[i]);
          });
          delete tab.dataset.caseLocked;
        }
      });
    }
    function guardCaseTab(event) {
      var tab = event.target.closest && event.target.closest("a.tab[data-case-locked]");
      if (!tab || (event.type === "keydown" && !["Enter"," "].includes(event.key))) return;
      event.preventDefault();
      event.stopImmediatePropagation();
    }
    if (match[1].toLowerCase() === "home") {
      ["click","keydown","pointerdown","mousedown","touchstart"].forEach(function (type) {
        form.addEventListener(type,guardCaseTab,{capture:true,passive:false});
      });
      syncCaseTabs();
    }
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
    // A non-modal editor uses the real View in place. Keep K2 pickers and
    // validation popups above it, and never duplicate input or file state.
    // K2 exposes the filename before the upload is bound to the File property.
    // Block only a premature native action. No file contents leave K2.
    var pendingUploads = new Set();
    function trackUpload(e) {
      var input = e.target;
      if (!input.matches || !input.matches('input[type=file]') || !input.id.endsWith("_file-inputId") || !input.files.length) return;
      var host = document.getElementById(input.id.replace(/_file-inputId$/, "_FilePanel"));
      if (!host || !form.contains(host) || !host.matches('[name="filEvidence"],[name="filSecond"],[name="filThird"],[name="filUpload"]')) return;
      pendingUploads.add(host);
      var watch = new MutationObserver(function () {
        if (host.classList.contains("uploaded") || !host.isConnected) {
          pendingUploads.delete(host);
          watch.disconnect();
        }
      });
      watch.observe(host,{attributes:true,attributeFilter:["class"]});
    }
    function guardUpload(e) {
      if (e.type === "keydown" && e.key !== "Enter" && e.key !== " ") return;
      var action = e.target.closest('[name="btnSave"],[name="btnSubmit"],[name="btnAttach"],[name="btnReviseFile"]');
      if (!action) return;
      for (var host of pendingUploads) {
        if (!host.isConnected || host.classList.contains("uploaded")) { pendingUploads.delete(host); continue; }
        if (!host.offsetWidth) continue;
        e.preventDefault();
        e.stopImmediatePropagation();
        var status = host.parentNode.querySelector(".k2-file-status");
        if (!status) {
          status = document.createElement("span");
          status.className = "k2-file-status";
          status.setAttribute("role","alert");
          host.after(status);
        }
        status.textContent = "Wait for the upload to finish. If it failed, select the file again.";
        host.scrollIntoView({block:"nearest"});
        setTimeout(function () { status.remove(); },4000);
        return;
      }
    }
    document.addEventListener("change",trackUpload,true);
    form.addEventListener("click",guardUpload,true);
    form.addEventListener("keydown",guardUpload,true);
    var editor, trigger, dismiss, revision, focusBefore;
    function closeEditor(restore) {
      if (!editor || !editor.hasAttribute("data-k2-editing")) return;
      editor.removeAttribute("data-k2-editing");
      editor.removeAttribute("role");
      editor.removeAttribute("aria-label");
      dismiss.hidden = true;
      trigger.hidden = false;
      if (restore && focusBefore && focusBefore.offsetWidth) focusBefore.focus();
    }
    function enhanceEditor() {
      var subject = form.querySelector('[name="txtSubject"]');
      var save = form.querySelector('[name="btnSave"]');
      if (!subject || !save || !form.querySelector('[name="lblSubject"]')) return;
      var row = subject.closest(".row");
      if (!row || !row.contains(save)) return;
      var key = form.querySelector('[name="dlbVersionKey"]');
      if (editor !== row) {
        editor = row;
        trigger = document.createElement("button");
        trigger.type = "button";
        trigger.className = "k2-editor-toggle";
        trigger.textContent = "Open in popup";
        trigger.setAttribute("aria-haspopup", "dialog");
        dismiss = document.createElement("button");
        dismiss.type = "button";
        dismiss.className = "k2-editor-toggle";
        dismiss.textContent = "Return to page";
        dismiss.hidden = true;
        var panel = editor.querySelector(".innerpanel");
        if (!panel) { editor = null; return; }
        panel.prepend(trigger, dismiss);
        trigger.addEventListener("click", function () {
          if (!subject.offsetWidth || subject.disabled) return;
          revision = key && key.textContent;
          focusBefore = trigger;
          editor.setAttribute("role","dialog");
          editor.setAttribute("aria-label","Edit details");
          editor.setAttribute("data-k2-editing",application);
          trigger.hidden = true;
          dismiss.hidden = false;
          subject.focus();
        });
        dismiss.addEventListener("click", function () { closeEditor(true); });
        editor.addEventListener("keydown", function (e) {
          if (e.key === "Escape" && !e.defaultPrevented &&
              !document.querySelector('.popup:not([style*="display: none"]), .input-control.active')) closeEditor(true);
        });
      }
      if (editor.hasAttribute("data-k2-editing") && (!subject.offsetWidth || (key && revision !== key.textContent))) closeEditor(false);
      trigger.hidden = !subject.offsetWidth || editor.hasAttribute("data-k2-editing");
    }
    // File bytes never enter the grid. Delegate to the authorized native
    // selection and Fetch actions and match the exact result before download.
    var inFlight = false;
    function inlineFiles() {
      var list = form.querySelector('[name="' + application + '.Files"]');
      var fetchButton = form.querySelector('[name="btnFetch"]');
      var selected = form.querySelector('[name="dlbDocumentKey"]');
      var version = form.querySelector('[name="txtFileVersion"]');
      var result = form.querySelector('[name="filDownload"]');
      var message = form.querySelector('[name="lblFileMessage"]');
      if (!list || !fetchButton || !selected || !version || !result || !message) return;
      for (var row of list.querySelectorAll("tr")) {
        var cells = row.querySelectorAll("span.runtime-list-item");
        if (cells.length !== 6 || !cells[1].offsetWidth || cells[1].parentNode.querySelector(".k2-file-link")) continue;
        var link = document.createElement("button");
        link.type = "button";
        link.className = "k2-file-link";
        link.textContent = "Download";
        link.setAttribute("aria-label","Download " + cells[1].textContent.trim());
        link.addEventListener("click", download);
        cells[1].parentNode.appendChild(link);
      }
      function download(event) {
        event.preventDefault();
        event.stopPropagation();
        if (inFlight) return;
        var button = event.currentTarget, tr = button.closest("tr");
        var fields = tr.querySelectorAll("span.runtime-list-item");
        var id = fields[0].textContent.trim(), file = fields[1].textContent.trim(), number = fields[3].textContent.trim();
        if (!/^\d+$/.test(id) || !/^\d+$/.test(number)) return;
        var started = Date.now(), sent = false;
        inFlight = true;
        button.setAttribute("aria-busy","true");
        function finish() { inFlight = false; button.removeAttribute("aria-busy"); }
        function tick() {
          if (!button.isConnected || !button.offsetWidth || Date.now()-started>12000 ||
              document.querySelector('.popup:not([style*="display: none"])')) return finish();
          var match = tr.classList.contains("selected") && selected.textContent.trim() === id && version.value === number;
          if (sent && !match) return finish();
          if (!sent && match && fetchButton.offsetWidth && !result.offsetWidth) {
            sent = true;
            fetchButton.click();
          } else if (sent && match && result.offsetWidth &&
                     [file + " (version " + number + ") is ready.",file + " \u00b7 version " + number + " is ready."].includes(message.textContent.trim())) {
            var target = result.querySelector(".file-label");
            finish();
            if (target) target.click();
            return;
          }
          setTimeout(tick,100);
        }
        var reset = form.querySelector('[name="btnClearFile"]');
        if (reset && reset.offsetWidth) reset.click();
        setTimeout(function () {
          if (!button.isConnected || !button.offsetWidth) return finish();
          fields[1].click();
          setTimeout(tick,150);
        },180);
      }
    }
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
      if (!header || header.querySelector('input:not([type=hidden]),button,select:not([data-picker]),textarea,a[href]:not(.collapse-vertical):not([name^="Go to "]):not([data-k2-page])')) return;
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
        var current = identity.textContent.trim().replace(/^(.+?)\s+\u00b7\s+((?:(?:Submitter|Manager|Reviewer|Finance|Superuser)(?:, |$))+)$/, "$1 ($2)");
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
          // An adjacent group may contain one chart or several.
          var row = chart;
          while (row && row.querySelector(".GenericChartContainer")) {
            row.setAttribute("data-k2-summary", "chart");
            row = row.nextElementSibling;
          }
          if (row === chart.nextElementSibling && row?.querySelector(".grid"))
            row.setAttribute("data-k2-summary", "filters");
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
      if (typeof presentWorkspace === "function") presentWorkspace(header);
      if (match[1].toLowerCase() === "home") {
        syncCaseTabs();
        enhanceEditor();
        inlineFiles();
      }
    }
    function queue() { if (!queued) { queued = true; requestAnimationFrame(apply); } }
    form.addEventListener("click", function () { setTimeout(queue,300); });
    window.addEventListener("resize", queue);
    observer = new MutationObserver(queue);
    observer.observe(form, { childList: true, characterData: true, subtree: true });
    window.addEventListener("pagehide", function () { document.removeEventListener("change",trackUpload,true); window.removeEventListener("resize", queue); observer.disconnect(); if (chartObserver) chartObserver.disconnect(); cancelAnimationFrame(repaint); }, { once: true });
    queue();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start, { once: true });
  else start();
}());
