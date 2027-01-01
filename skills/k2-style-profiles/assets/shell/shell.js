/* k2style: designer-guard */
(function () {
  "use strict";
  var html = document.documentElement;
  var application = "__CODE__";
  var options = __OPTIONS__;
  if (html.matches(".designer,[data-designer=true]") || window.self !== window.top) return;
  var route = /^\/Runtime\/(?:Runtime\/)?Form\/([^/]+)\/?$/i.exec(location.pathname);
  var page = route && decodeURIComponent(route[1]).toLowerCase();
  page = options.forms.find(function (name) { return name.toLowerCase() === page; });
  if (!page) return;
  page = page.toLowerCase();
  // One language choice for every application on this server. K2 reads it from the address,
  // and its own page links drop it, so it is put back before the page is used.
  var spoken = "k2-shell-language";
  function offered(code) { return options.languages.some(function (l) { return l.code === code; }); }
  function address(code) { var url = new URL(location.href); url.searchParams.set("_ui-culture", code); return url.href; }
  if (options.languages.length && !new URL(location.href).searchParams.has("_ui-culture")) {
    var kept = null;
    try { kept = localStorage.getItem(spoken); } catch (e) { /* The K2 language preference still applies. */ }
    if (kept && offered(kept)) { location.replace(address(kept)); return; }
  }
  var once = "k2Shell" + application;
  if (Object.prototype.hasOwnProperty.call(window, once)) return;
  Object.defineProperty(window, once, { value: true });
  var stop = Date.now() + 20000;

  function start() {
    if (html.matches(".designer,[data-designer=true]")) return;
    var found = document.querySelectorAll(".runtime-content > .runtime-form");
    if (found.length !== 1) {
      if (Date.now() < stop) setTimeout(start, 100);
      return;
    }
    var form = found[0], queued = false;
    var sizes = new ResizeObserver(function (entries) { entries.forEach(function (entry) { span(entry.target); }); });
    // Native K2 controls keep their events, bindings and visibility. This script labels them
    // for the stylesheet, lifts the header above the tabs and hides Views that have nothing to show.
    function set(el, key, value) { if (el && el.dataset[key] !== value) el.dataset[key] = value; }
    function flag(el, key, on) { if (el && el.hasAttribute("data-" + key) !== on) el.toggleAttribute("data-" + key, on); }
    function text(el) { return el ? el.textContent.trim() : ""; }
    function make(tag, name, parent, value) {
      var el = document.createElement(tag);
      el.dataset.shell = name;
      if (value) el.textContent = value;
      if (parent) parent.appendChild(el);
      return el;
    }

    function shellHeader() {
      var title = form.querySelector('[name="dlbApplicationTitle"]');
      var view = title && title.closest(".view");
      if (!view) return;
      if (view.parentElement !== form) {
        var origin = view.closest(".row");
        if (!origin || origin.querySelectorAll(".view").length !== 1) return;
        set(origin, "shellOrigin", "");
        form.prepend(view);
      }
      set(view, "shellHeader", application);
      set(title, "mark", options.mark);
      set(view, "nav", options.nav || "top");
      set(form, "nav", options.nav || "top");
      set(form, "density", options.density || "normal");
      set(form, "width", options.width || "normal");
      if (options.logo && title.dataset.logo !== "1") { title.dataset.logo = "1"; title.style.setProperty("--shell-logo", 'url("' + options.logo + '")'); }
      if (!title.hasAttribute("role")) title.setAttribute("role", "banner");
      view.querySelectorAll(".root-table > .editor-cell").forEach(function (cell) {
        var control = cell.querySelector(":scope > .SFC:not([name$=' caption']), :scope > .input-control");
        var name = control && control.getAttribute("name");
        if (control === title) set(cell, "part", "title");
        else if (control && control.matches("a")) {
          set(cell, "part", "nav");
          var here = options.links[name] === page;
          if (here && !control.hasAttribute("aria-current")) control.setAttribute("aria-current", "page");
        } else if (cell.querySelector(":scope > .select-box")) set(cell, "part", "switch");
        else if (control && control.matches("[class*=DataLabel]")) set(cell, "part", "person");
      });
      languages(view);
    }

    function heading() {
      var words = options.pages[page];
      if (!words) return;
      var drawn = form.querySelector('[data-shell="heading"]');
      // Runtime names its culture after the first pass, so a drawn heading is worded again.
      if (drawn) { reword(drawn.querySelector("h1"), words.title); reword(drawn.querySelector("p"), words.intro); return; }
      var box = make("div", "heading");
      var title = make("h1", "title", box, say(words.title));
      title.tabIndex = -1;
      if (words.intro) make("p", "intro", box, say(words.intro));
      var header = form.querySelector("[data-shell-header]");
      if (header) header.after(box); else form.prepend(box);
    }

    // Words the shell adds, and fixed wording held in application data, are not K2 captions,
    // so K2 translation never reaches them. "{}" in an entry stands for a part that varies.
    var shapes = {};
    function culture() { return String(window.currentCulture || new URL(location.href).searchParams.get("_ui-culture") || ""); }
    function say(words, depth) {
      var lang = culture().slice(0, 2), own = options.text[lang];
      if (!own || !words) return words;
      if (Object.prototype.hasOwnProperty.call(own, words)) return own[words];
      var date = /^(\d{1,2}) (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec) (\d{4}), (\d\d):(\d\d)$/.exec(words);
      if (date) {
        var month = "JanFebMarAprMayJunJulAugSepOctNovDec".indexOf(date[2].slice(0, 3)) / 3;
        return new Date(+date[3], month, +date[1], +date[4], +date[5]).toLocaleString(culture(), { day: "numeric", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" });
      }
      if ((depth || 0) > 2) return words;
      shapes[lang] = shapes[lang] || Object.keys(own).filter(function (k) { return k.indexOf("{}") >= 0; })
        .sort(function (a, b) { return b.replace(/\{\}/g, "").length - a.replace(/\{\}/g, "").length; })
        .map(function (k) { return { of: new RegExp("^" + k.split("{}").map(function (p) { return p.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"); }).join("(.+?)") + "$"), to: own[k] }; });
      for (var i = 0; i < shapes[lang].length; i++) {
        var found = shapes[lang][i].of.exec(words);
        if (found) { var n = 1; return shapes[lang][i].to.replace(/\{\}/g, function () { return say(found[n++], (depth || 0) + 1); }); }
      }
      return words;
    }

    // The value stays in the control for K2 rules and saving. The stylesheet shows the translation over it.
    function worded() {
      var words = options.text[culture().slice(0, 2)];
      form.querySelectorAll('.runtime-list-item, [class*="DataLabel"]').forEach(function (el) {
        if (el.children.length) return;
        var cell = el.closest("td[data-col]");
        if (cell && options.verbatim.indexOf(cell.dataset.col) >= 0) return;
        var value = el.textContent.trim(), shown = words ? say(value) : value;
        // Computed decimals arrive padded (15.000000000). Two-decimal amounts are left alone.
        if (/^-?\d+\.\d*?0{3,}$/.test(shown)) shown = String(Number(shown));
        if (shown === value) { if (el.dataset.say) delete el.dataset.say; return; }
        if (el.dataset.say === shown) return;
        delete el.dataset.say;
        el.style.setProperty("--say-size", getComputedStyle(el).fontSize);
        el.dataset.say = shown;
      });
    }

    function languages(view) {
      var table = view.querySelector(".root-table");
      if (!options.languages.length || !table) return;
      var cell = table.querySelector(':scope > [data-shell="language"]');
      if (!cell) {
        cell = make("div", "language", table);
        cell.className = "editor-cell";
        cell.dataset.part = "language";
        var box = make("select", "languages", cell);
        options.languages.forEach(function (l) { var item = make("option", "language-name", box, l.name); item.value = l.code; item.lang = l.code; });
        box.addEventListener("change", function () {
          try { localStorage.setItem(spoken, box.value); } catch (e) { /* The address still carries it. */ }
          location.assign(address(box.value));
        });
      }
      var list = cell.querySelector("select"), now = culture();
      var match = options.languages.find(function (l) { return l.code === now; }) || options.languages.find(function (l) { return l.code.slice(0, 2) === now.slice(0, 2); }) || options.languages[0];
      if (list.value !== match.code) list.value = match.code;
      var label = say("Language");
      if (list.getAttribute("aria-label") !== label) list.setAttribute("aria-label", label);
    }

    function reword(node, words) {
      if (node && words && node.textContent !== say(words)) node.textContent = say(words);
    }

    function rowsOf(grid) {
      return Array.from(grid.querySelectorAll(".grid-content-table tr")).filter(function (tr) {
        return tr.querySelector(".runtime-list-item") && !tr.classList.contains("empty-grid") && !tr.classList.contains("action-row");
      });
    }

    function tone(property, value) {
      // A colour may be set for one column, or for a word in whichever column shows it.
      var everywhere = options.tones[value];
      var custom = (options.tones[property] && options.tones[property][value]) || (typeof everywhere === "string" && everywhere);
      if (custom) return custom;
      if (/^(0|)$/.test(value)) return "quiet";
      if (/overdue|late|missed|reject|fail|alerted/i.test(value)) return "bad";
      if (/return|changes requested|waiting|on hold|due soon/i.test(value)) return "warn";
      if (/^(on time|met|complete|completed|closed|decided|approved|confirmed|accepted|delivered|resolved|done)$/i.test(value)) return "good";
      if (/progress|active|submitted|review|open|planned/i.test(value)) return "live";
      return "quiet";
    }

    function list(grid, spec, view) {
      var heads = Array.from(grid.querySelectorAll(".grid-column-header-table tr:first-child > td"));
      var visible = heads.map(function (td) { return text(td.querySelector(".grid-column-header-text")); });
      // A translated heading is matched by its translation. Failing that, a column is known by its position,
      // which is only right when the list names its columns in the order Runtime draws them.
      var translated = {};
      Object.keys(spec.columns).forEach(function (caption) { translated[say(caption)] = spec.columns[caption]; });
      var names = visible.map(function (caption, i) { return spec.columns[caption] || translated[caption] || (visible.length === spec.order.length && spec.order[i]) || ""; });
      var weights = names.map(function (n, i) {
        return heads[i].classList.contains("hidden") ? 0 : options.weights[n] || (options.wide.indexOf(n) >= 0 ? 30 : options.narrow.indexOf(n) >= 0 || heads[i].hasAttribute("data-number") ? 10 : 15);
      });
      var total = weights.reduce(function (a, b) { return a + b; }, 0);
      grid.querySelectorAll(".grid-column-header-table colgroup,.grid-content-table colgroup").forEach(function (group) {
        Array.from(group.children).forEach(function (col, i) {
          var width = weights[i] ? (100 * weights[i] / total).toFixed(2) + "%" : "";
          if (width && col.dataset.w !== width) { col.style.width = width; col.dataset.w = width; }
        });
      });
      var rows = rowsOf(grid);
      rows.forEach(function (tr) {
        Array.from(tr.children).forEach(function (td, i) {
          if (td.querySelector(".grid-content-cell.numeric")) flag(heads[i], "number", true);
          if (weights[i] === 0) { flag(td, "gone", true); if (names[i]) set(td, "col", names[i]); return; }
          if (!names[i]) return;
          set(td, "col", names[i]);
          set(td, "label", visible[i]);
          if (options.pills.indexOf(names[i]) >= 0) {
            var item = td.querySelector(".runtime-list-item"), value = text(item);
            set(td, "tone", value ? tone(names[i], value) : "none");
          }
        });
        if (view.dataset.kind === "steps" || view.dataset.kind === "tracker") {
          var state = tr.querySelector('[data-col="' + spec.status + '"]');
          set(tr, "tone", state ? state.dataset.tone : "quiet");
        }
      });
      var loaded = grid.querySelector(".grid-content-table") && !grid.querySelector(".grid-body .loader");
      flag(view, "no-rows", !!loaded && !rows.length);
      if (spec.match) current(rows, spec);
      if (spec.matrix) matrix(grid, rows, spec, view);
      // A single page needs no pager.
      var page = grid.querySelector(".grid-paging-control input");
      flag(view, "one-page", rows.length < spec.size && (!page || Number(page.value) <= 1));
      if (spec.empty) {
        var note = view.querySelector('[data-shell="empty"]');
        if (!note) { note = make("p", "empty", null, say(spec.empty)); grid.after(note); }
        reword(note, spec.empty);
      }
    }

    function cellText(tr, name) { return text(tr.querySelector('[data-col="' + name + '"] .runtime-list-item')); }

    // A queue beside an open record marks the row that names it.
    function current(rows, spec) {
      var open = text(form.querySelector('[name="' + spec.match + '"]'));
      rows.forEach(function (tr) {
        var key = cellText(tr, options.key);
        flag(tr, "current", !!key && (open === key || open.indexOf(key + " ") === 0));
      });
    }

    // A count of the loaded rows by two of their properties. A cell filters the list to its rows.
    // Only what the list already holds is counted, so it shows nothing the person may not read.
    function matrix(grid, rows, spec, view) {
      var want = spec.matrix, down = [], across = want.order.slice(), count = {}, most = 0;
      rows.forEach(function (tr) {
        var r = cellText(tr, want.rows), c = cellText(tr, want.cols);
        if (!r || !c) return;
        if (down.indexOf(r) < 0) down.push(r);
        if (across.indexOf(c) < 0) across.push(c);
        var at = r + "|" + c;
        count[at] = (count[at] || 0) + 1;
        if (count[at] > most) most = count[at];
      });
      down.sort();
      var pick = view.dataset.pick || "";
      if (pick && !count[pick]) pick = "";
      rows.forEach(function (tr) { flag(tr, "filtered", !!pick && cellText(tr, want.rows) + "|" + cellText(tr, want.cols) !== pick); });
      var box = view.querySelector('[data-shell="matrix"]');
      var drawn = JSON.stringify([down, across, count, pick]);
      if (box && box.dataset.drawn === drawn) return;
      if (!box) { box = make("div", "matrix"); grid.before(box); }
      box.dataset.drawn = drawn;
      box.textContent = "";
      if (!down.length) return;
      make("p", "matrix-title", box, say(want.title));
      var table = make("table", "matrix-table", box), head = table.insertRow();
      head.appendChild(document.createElement("th"));
      across.forEach(function (c) { var th = document.createElement("th"); th.textContent = say(c); th.scope = "col"; head.appendChild(th); });
      down.forEach(function (r) {
        var line = table.insertRow(), th = document.createElement("th");
        th.textContent = say(r); th.scope = "row"; line.appendChild(th);
        across.forEach(function (c) {
          var at = r + "|" + c, n = count[at] || 0, cell = line.insertCell();
          var button = make("button", "matrix-cell", cell, String(n));
          button.type = "button";
          button.disabled = !n;
          button.dataset.level = n ? String(Math.ceil(4 * n / most)) : "0";
          button.setAttribute("aria-label", r + ", " + c + ": " + n);
          button.setAttribute("aria-pressed", String(pick === at));
          button.addEventListener("click", function (event) {
            event.preventDefault();
            event.stopPropagation();
            view.dataset.pick = pick === at ? "" : at;
            queue();
          });
        });
      });
      if (pick) make("p", "matrix-note", box, "Showing " + pick.replace("|", ", ") + ". Select the cell again to show all.");
    }

    // A K2 grid cell keeps its place even when its control is hidden. Flow the cells instead.
    function panel(view) {
      var shown = false, leads = 0;
      view.querySelectorAll(".root-table").forEach(function (table) {
        var columns = (table.style.gridTemplateColumns || "").trim().split(/\s+/).length || 1;
        table.querySelectorAll(":scope > .editor-cell").forEach(function (cell) {
          if (cell.querySelector(':scope > [name="tblDebug"]')) { set(cell, "cell", "debug"); return; }
          var caption = cell.querySelector(':scope > [name$=" caption"]');
          var control = cell.querySelector(":scope > .SFC:not([name$=' caption']), :scope > .input-control, :scope > .file-wrapper");
          var kind = !control ? "other" : control.matches("a") ? "action" : control.matches("[class*=DataLabel]") ? "value" : control.matches("[class*=-Label]") ? "words" : "input";
          set(cell, "cell", kind);
          var span = (Number(cell.style.gridColumnEnd) - Number(cell.style.gridColumnStart)) / columns;
          set(cell, "span", span > 0.9 ? "full" : span > 0.4 ? "half" : "part");
          var off = kind === "value" ? control.matches(".hidden,.empty") || !text(control) || !!(options.task && options.task.source && control.getAttribute("name") === options.task.source) :
            kind === "action" || kind === "words" ? control.classList.contains("hidden") : !!(caption && caption.classList.contains("hidden"));
          flag(cell, "off", off);
          // A sentence among large figures is read, not scanned.
          if (kind === "value" && view.dataset.kind === "figures") flag(cell, "words", text(control).length > 24 || /\s.*[.!?]$/.test(text(control).trim()));
          if (kind === "words") flag(cell, "step", /^\d+\.\s/.test(text(control)));
          if (kind === "value" && options.pills.indexOf((control.getAttribute("name") || "").replace(/^(lbl|dlb|out)/, "")) >= 0)
            set(cell, "tone", tone("", text(control)));
          if (!off) shown = true;
          if (view.dataset.kind === "record" && kind === "value" && span > 0.9 && leads < 2) { if (cell.dataset.lead !== String(++leads)) cell.dataset.lead = leads; }
        });
      });
      // Buttons that K2 keeps on their own row start a new line here too.
      view.querySelectorAll('[data-cell="input"] + .editor-cell[data-cell="action"], [data-cell="input"] ~ .editor-cell[data-cell="action"]').forEach(function (cell) {
        var before = cell.previousElementSibling;
        while (before && before.hasAttribute("data-off")) before = before.previousElementSibling;
        if (!before || before.dataset.cell !== "input" || before.style.gridRowStart === cell.style.gridRowStart || cell.hasAttribute("data-off")) return;
        var gap = before.nextElementSibling;
        if (!gap.matches('[data-shell="break"]')) { gap = make("span", "break"); gap.setAttribute("aria-hidden", "true"); before.after(gap); }
      });
      return shown;
    }

    function cards(view) {
      view.querySelectorAll(".root-table > .editor-cell").forEach(function (cell) {
        var control = cell.querySelector(":scope > .SFC");
        var name = control && control.getAttribute("name") || "";
        set(cell, "card", /^dlb(?!Debug)/.test(name) ? "value" : /^lbl/.test(name) ? "name" : "other");
        if (/^dlb/.test(name)) flag(cell, "zero", /^(0|)$/.test(text(control)));
      });
    }

    // K2 sizes chart text in rem against a small root size. Use the public Kendo options for
    // readable labels, the palette colour and whole steps for small counts. Drill events remain.
    function chart(view, spec) {
      var el = view.querySelector('[data-role="chart"]'), $ = window.jQuery;
      var widget = el && $ && $(el).data("kendoChart");
      if (!widget || !widget.options.series || !widget.options.series.length || (el.dataset.drawn && el.dataset.drawn === widget.options.uid)) return;
      var css = getComputedStyle(form), ink = css.getPropertyValue("--k2sp-text").trim(), font = '13px "Segoe UI",system-ui,sans-serif';
      var data = widget.dataSource && widget.dataSource.view ? widget.dataSource.view() : [];
      var top = 0;
      widget.options.series.forEach(function (s) {
        (s.data || data).forEach(function (d) { var v = Number(d && typeof d === "object" ? d[s.field] : d); if (v > top) top = v; });
      });
      var axis = { labels: { font: font, color: ink } };
      // The chart measures the words it places, so it is handed the translation before it draws.
      if (options.text[culture().slice(0, 2)]) axis.labels.template = function (e) { return say(String(e.value)); };
      var change = { transitions: false, chartArea: { height: spec.height ? spec.height - 50 : undefined }, categoryAxis: axis,
        valueAxis: { labels: { font: font, color: ink }, minorGridLines: { visible: false } },
        series: widget.options.series.map(function (s) {
          return Object.assign({}, s, { color: css.getPropertyValue("--k2sp-accent").trim(), border: { width: 0 }, gap: 0.7,
            labels: Object.assign({}, s.labels, { font: '600 ' + font, color: ink, opacity: 1, position: "outsideEnd" }) });
        }) };
      if (top > 0 && top <= 6) { change.valueAxis.majorUnit = 1; change.valueAxis.max = top + 1; }
      var uid = application + Date.now();
      change.uid = uid;
      el.dataset.drawn = uid;
      try { widget.setOptions(change); } catch (e) { /* The native chart stays as K2 drew it. */ }
    }

    function views() {
      form.querySelectorAll(".panel[name],.grid[name]").forEach(function (el) {
        var name = el.getAttribute("name"), spec = options.views[name] || options.views[name.replace(/\d+$/, "")];
        // K2 adds a number when a View shares its name with something else on the Form.
        if (!spec) return;
        var view = el.closest(".view"), row = view && view.closest(".row"), shown = true;
        if (!view || view.hasAttribute("data-shell-header")) return;
        set(view, "kind", spec.kind);
        if (spec.kind === "cards") cards(view);
        else if (el.matches(".grid") && !spec.columns) {
          // An editable list keeps K2's own columns and editors. It only needs the card around it.
          flag(view, "editable", true);
        } else if (el.matches(".grid")) {
          list(el, spec, view);
          shown = !(spec.hideEmpty && view.hasAttribute("data-no-rows"));
        } else if (spec.kind === "chart") chart(view, spec);
        else shown = panel(view);
        if (row) {
          flag(row, "off", !shown);
          set(row, "area", spec.area || "main");
        }
      });
      // K2 sizes and shows Views through .form > .row > .view, so rows are never moved.
      // The stylesheet places them in two columns and these spans let each column flow on its own.
      form.querySelectorAll(".form").forEach(function (host) {
        var own = Array.from(host.children).filter(function (el) { return el.matches(".row[data-area]"); });
        var has = function (area) { return own.some(function (r) { return r.dataset.area === area && !r.hasAttribute("data-off"); }); };
        flag(host, "columns", has("aside") || has("queue"));
        flag(host, "queue", has("queue"));
        flag(host, "aside", has("aside"));
        own.forEach(function (r) { if (!r.dataset.seen) { r.dataset.seen = "1"; sizes.observe(r.querySelector(".view")); } });
      });
      form.querySelectorAll(".form-tabs").forEach(function (box) {
        var tabs = Array.from(box.querySelectorAll(":scope > ul.tab-box-tabs > li")).filter(function (li) {
          return [li, li.firstElementChild].every(function (el) { return el && getComputedStyle(el).display !== "none"; });
        });
        // A page may keep a second tab only to hold the native Worklist its task links come from.
        flag(box, "one-tab", tabs.length < 2 || !!(options.pages[page] && options.pages[page].tabs === false));
      });
    }
    function span(view) {
      var row = view.closest(".row"), height = view.offsetHeight;
      if (row && height) row.style.setProperty("--span", Math.ceil((height + 20) / 4));
    }

    // The native worklist remains the way to open a task. Match its title, then use its own link.
    function taskLink(wanted) {
      var match = wanted && Array.from(form.querySelectorAll("tr.WorklistItemGridRow")).filter(function (row) {
        return Array.from(row.querySelectorAll("td[title]")).some(function (td) { return td.title === wanted; });
      });
      return match && match.length === 1 ? match[0].querySelector(".WorklistItemFirstCell span") : null;
    }
    // A record page has no worklist. Its button goes to the worklist page, which then opens the remembered task once.
    var memory = "k2-shell-task-" + application;
    function remember(event) {
      var spec = options.task;
      if (!spec || !spec.button || (event.type === "keydown" && event.key !== "Enter")) return;
      if (!event.target.closest || !event.target.closest('[name="' + spec.button + '"]')) return;
      var wanted = text(form.querySelector('[name="' + spec.source + '"]'));
      try { if (wanted) sessionStorage.setItem(memory, Date.now() + "|" + wanted); } catch (e) { /* The task list is still shown. */ }
    }
    function resume() {
      var spec = options.task, saved, at;
      if (!spec || !spec.button || !form.querySelector('.grid[name="' + spec.view + '"]')) return;
      try { saved = sessionStorage.getItem(memory); } catch (e) { return; }
      if (!saved) return;
      at = saved.indexOf("|");
      var fresh = Date.now() - Number(saved.slice(0, at)) < 20000, link = fresh && taskLink(saved.slice(at + 1));
      if (fresh && !link) return;
      sessionStorage.removeItem(memory);
      if (link) link.click();
    }
    function openTask(event) {
      var spec = options.task;
      if (!spec || (event.type === "keydown" && event.key !== "Enter")) return;
      var tr = event.target.closest && event.target.closest('.grid[name="' + spec.view + '"] .grid-content-table tr');
      if (!tr) return;
      var link = taskLink(text(tr.querySelector('[data-col="' + spec.title + '"]')));
      if (!link) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      set(tr, "opening", "");
      link.click();
    }

    function apply() {
      queued = false;
      if (!form.isConnected || html.matches(".designer,[data-designer=true]")) { observer.disconnect(); sizes.disconnect(); return; }
      shellHeader();
      heading();
      views();
      worded();
      resume();
      form.querySelectorAll('[name="lblMessage"]').forEach(function (el) {
        if (!el.hasAttribute("aria-live")) el.setAttribute("aria-live", "polite");
      });
      flag(form, "refused", !!form.querySelector('[name="lblAccessNotice"]:not(.hidden)'));
      if (form.getAttribute("data-k2-workspace") !== application) form.setAttribute("data-k2-workspace", application);
    }
    function queue() { if (!queued) { queued = true; requestAnimationFrame(apply); } }
    ["click", "keydown"].forEach(function (type) { form.addEventListener(type, openTask, true); form.addEventListener(type, remember, true); });
    var observer = new MutationObserver(queue);
    observer.observe(form, { childList: true, characterData: true, subtree: true, attributes: true, attributeFilter: ["class"] });
    window.addEventListener("pagehide", function () { observer.disconnect(); sizes.disconnect(); }, { once: true });
    apply();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start, { once: true });
  else start();
}());
