    var options = __OPTIONS__;
    var words = __LEXICON__;
    var arabic = false, role = "", languageKey = "k2." + application + ".language";
    try { arabic = options.arabic && localStorage.getItem(languageKey) === "ar"; } catch (_) {}
    function phrase(en) { return arabic && Object.prototype.hasOwnProperty.call(words,en) ? words[en] : en; }
    function node(tag, parent, caption) {
      var el = document.createElement(tag);
      if (caption) el.textContent = phrase(caption);
      parent.appendChild(el);
      return el;
    }
    function updateText(el,value) {
      if (el.textContent !== value) el.textContent = value;
    }
    function localize() {
      if (!options.arabic) return;
      form.setAttribute("dir",arabic ? "rtl" : "ltr");
      form.setAttribute("lang",arabic ? "ar" : "en");
      form.querySelectorAll('[name="txtFind"] .input-control-watermark, [name="txtFind"] .watermark, [name="txtFind"] [class*="watermark" i]').forEach(function (el) {
        if (!el.children.length && ["Search term",words["Search term"]].includes(el.textContent.trim())) updateText(el,phrase("Search term"));
      });
      form.querySelectorAll('input[placeholder],textarea[placeholder]').forEach(function (field) {
        var hint = field.dataset.baseHint || field.placeholder;
        if (!Object.prototype.hasOwnProperty.call(words,hint)) return;
        field.dataset.baseHint = hint;
        if (field.placeholder !== phrase(hint)) field.placeholder = phrase(hint);
      });
      // Update static captions only. Skip data labels, row values, free text and workflow payloads.
      form.querySelectorAll(".tab-text,.panel-header-text,.grid-header-text,.grid-column-header-text,.SourceCode-Forms-Controls-Web-Label,a.SourceCode-Forms-Controls-Web-Button,[data-k2-static],.input-control-watermark,.watermark").forEach(function (el) {
        if (el.closest(".grid-body, [contenteditable=true]")) return;
        var walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT), t;
        while ((t = walker.nextNode())) {
          var text = t.nodeValue.trim();
          if (!text) continue;
          if (t.k2Original && text !== t.k2Original && text !== words[t.k2Original]) delete t.k2Original;
          if (!t.k2Original && Object.prototype.hasOwnProperty.call(words,text)) t.k2Original = text;
          if (t.k2Original && text !== phrase(t.k2Original)) t.nodeValue = phrase(t.k2Original);
        }
        ["title","aria-label"].forEach(function (a) {
          var key = "data-base-" + a, base = el.getAttribute(key) || el.getAttribute(a);
          if (!base || !Object.prototype.hasOwnProperty.call(words,base)) return;
          if (!el.hasAttribute(key)) el.setAttribute(key,base);
          if (el.getAttribute(a) !== phrase(base)) el.setAttribute(a,phrase(base));
        });
      });
    }
    function presentWorkspace(header) {
      var main = match[1].toLowerCase() === "home";
      var flag = main && form.querySelector('[name="dlbCanSwitch"]');
      var admin = !!(options.preview && flag && /^(true|1)$/i.test(flag.textContent.trim()));
      var tabs = Array.from(form.querySelectorAll(".form-tabs > .tab-box-tabs a.tab"));
      tabs.forEach(function (a) {
        var label = a.querySelector(".tab-text");
        if (label && !a.dataset.originalTab) a.dataset.originalTab = label.textContent.trim();
      });
      function visit(name) {
        var target = tabs.find(function (a) { return a.dataset.originalTab === name; });
        if (target && target.getAttribute("aria-disabled") !== "true") target.click();
      }
      var tools = form.querySelector("[data-workspace-tools]");
      if (!admin && role) { role=""; visit("Home"); }
      if (tools && tools.dataset.admin !== String(admin)) { tools.remove(); tools = null; }
      if (!tools && (admin || options.arabic)) {
        tools = document.createElement("div");
        tools.dataset.workspaceTools = application;
        tools.dataset.admin = String(admin);
        header.querySelector(".innerpanel").appendChild(tools);
        function picker(name,values,current,change) {
          var label = node("label",tools);
          node("span",label,name).dataset.k2Static = "";
          var select = node("select",label);
          select.dataset.k2Static = "";
          select.dataset.picker = name;
          values.forEach(function (v) { node("option",select,v[1]).value=v[0]; });
          select.value = current;
          select.addEventListener("change",function () { change(select.value); });
        }
        if (admin) {
          node("small",tools,"Demo view · signed-in rights apply").dataset.k2Static="";
          picker("Role", [["","Superuser"],["personal","Submitter"],["pipeline","Reviewer"],["operations","Manager"]],role,function (value) {
            role=value;
            presentWorkspace(header);
            visit(value==="pipeline" ? "Tasks" : "Home");
            window.dispatchEvent(new Event("resize"));
          });
        }
        if (options.arabic) picker("Language",[["en","English"],["ar","العربية"]],arabic?"ar":"en",function (value) {
          arabic=value==="ar";
          try { localStorage.setItem(languageKey,value); } catch (_) {}
          presentWorkspace(header);
          window.dispatchEvent(new Event("resize"));
        });
      }
      var start = main && form.querySelector('[name="btnNew"]')?.closest(".row");
      if (start) {
        var home = start.parentElement;
        var view = role || options.landing;
        home.dataset.landing = view;
        var intro = home.querySelector("[data-landing-intro]");
        if (!intro) {
          intro = document.createElement("section");
          intro.dataset.landingIntro = application;
          start.before(intro);
          node("h2",intro); node("p",intro);
        }
        var captions = {
          personal:["Request centre","Start a request or open an existing one to check progress."],
          pipeline:["Review queue","Open Tasks for assigned work. Search here for supporting details."],
          operations:["Operations overview","Review priorities and open a case for its actions and history."]
        }[view];
        updateText(intro.firstChild,phrase(captions[0]));
        updateText(intro.lastChild,phrase(captions[1]));
        home.dataset.preview = role;
        // Use only the already authorized aggregate results. Never infer totals from a page of the register.
        var summary = home.querySelector('[name$=".Summary"]');
        var strip = summary && summary.closest(".row");
        if (strip) {
          var cards = strip.querySelector("[data-status-cards]");
          if (!cards) {
            cards = node("div",strip);
            cards.dataset.statusCards = application;
          }
          var totals = [];
          summary.querySelectorAll(".grid-body tr").forEach(function (row) {
            var values = Array.from(row.querySelectorAll("span.runtime-list-item")).map(function (cell) { return cell.textContent.trim(); });
            if (values.length === 2 && values[0] && /^\d+$/.test(values[1])) totals.push(values);
          });
          var stamp = JSON.stringify([arabic,totals]);
          if (cards.dataset.stamp !== stamp) {
            cards.dataset.stamp=stamp;
            cards.replaceChildren();
            totals.forEach(function (entry) {
              var item=node("div",cards);
              node("span",item,entry[0]);
              node("strong",item,entry[1]);
            });
          }
        }
      }
      localize();
    }
