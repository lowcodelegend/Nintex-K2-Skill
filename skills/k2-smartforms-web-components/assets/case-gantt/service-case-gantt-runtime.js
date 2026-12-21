(function () {
  "use strict";

  const asBoolean = value => value === true || String(value).toLowerCase() === "true";
  function dimension(value, fallback) {
    const raw = String(value ?? "").trim();
    if (/^\d{1,5}(px)?$/i.test(raw) && parseInt(raw, 10) <= 32767) return parseInt(raw, 10) + "px";
    return /^\d{1,3}(\.\d+)?%$/.test(raw) && parseFloat(raw) <= 100 ? raw : fallback;
  }

  function starterChanged(control, property) {
    if (window.K2 && typeof window.K2.RaisePropertyChanged === "function") {
      window.K2.RaisePropertyChanged(control, property);
    }
  }

  function starterLoadStyles(control, parent) {
    if (!control.ControlType) control.ControlType = "service-case-gantt";
    if (!Array.isArray(control.RuntimeStyleFileNames) || control.RuntimeStyleFileNames.length === 0) {
      control.RuntimeStyleFileNames = ["service-case-gantt-runtime.css"];
    }
    if (!Array.isArray(control.DesigntimeStyleFileNames)) control.DesigntimeStyleFileNames = [];
    const styles = window.SourceCode && window.SourceCode.Forms && window.SourceCode.Forms.ControlStyles;
    // K2 can wait indefinitely for a stylesheet load event after a stale resource hash.
    // Keep native content usable, signal degraded styling and release detached hosts.
    return new Promise(resolve => {
      let done = false;
      const finish = ok => {
        if (done) return;
        done = true;
        clearTimeout(timer);
        control._cancelStyles = null;
        resolve(ok);
      };
      const timer = setTimeout(() => finish(false), 5000);
      control._cancelStyles = () => finish(false);
      try {
        if (typeof styles?.loadStyleResources !== "function") return finish(false);
        Promise.resolve(styles.loadStyleResources(control, parent)).then(() => finish(true), () => finish(false));
      } catch { finish(false); }
    });
  }

  if (!window.customElements.get("service-case-gantt")) {
    window.customElements.define("service-case-gantt", class CaseSchedule extends K2BaseControl {
      constructor() {
        super();
        this._value = "";
        this._width = "100%";
        this._height = "400px";
        this._isVisible = true;
        this._isEnabled = true;
        this._isReadOnly = false;
        this._tabIndex = "0";
        this._rendering = false;
        this._stylesReady = null;
      }
      static get observedAttributes() {
        return ["controlstyle", "name", "controltype", "value", "width", "height", "isvisible", "isenabled", "isreadonly", "tabindex", "loadonvisible"];
      }
      get Data() { return this._rows || []; }
      set Data(value) {
        if (typeof value === "string") {
          try { value = JSON.parse(value); } catch { value = null; }
        }
        this._rows = Array.isArray(value) ? value.slice(0,200) : [];
        this._warning = !Array.isArray(value) ? "Invalid activity data." :
          value.length > 200 ? "Showing the first 200 activities." : "";
        this.render();
      }
      listItemsChangedCallback(itemsChangedEventArgs) {
        if (this._lazy && !this._busy) return;
        this._busy = false;
        clearTimeout(this._timeout);
        if (this._dirty) { this._dirty = false; this.refreshSchedule(); return; }
        this._loaded = true;
        this.Data = itemsChangedEventArgs && itemsChangedEventArgs.NewItems || [];
      }

      get Value() { return this._value; }
      set Value(value) {
        const next = String(value ?? "");
        if (this._value === next) return;
        this._value = next;
        this.render();
        starterChanged(this, "Value");
      }
      get Width() { return this._width; }
      set Width(value) {
        const next = dimension(value, "100%");
        if (this._width === next) return;
        this._width = next;
        this.style.width = next;
        starterChanged(this, "Width");
      }
      get Height() { return this._height; }
      set Height(value) {
        const next = dimension(value, "400px");
        if (this._height === next) return;
        this._height = next;
        this.style.height = next;
        starterChanged(this, "Height");
      }
      get IsVisible() { return this._isVisible; }
      set IsVisible(value) {
        const next = asBoolean(value);
        if (this._isVisible === next) return;
        this._isVisible = next;
        this.style.display = next ? "" : "none";
        starterChanged(this, "IsVisible");
      }
      get IsEnabled() { return this._isEnabled; }
      set IsEnabled(value) {
        const next = asBoolean(value);
        if (this._isEnabled === next) return;
        this._isEnabled = next;
        this.render();
        starterChanged(this, "IsEnabled");
      }
      get IsReadOnly() { return this._isReadOnly; }
      set IsReadOnly(value) {
        const next = asBoolean(value);
        if (this._isReadOnly === next) return;
        this._isReadOnly = next;
        this.render();
        starterChanged(this, "IsReadOnly");
      }
      get TabIndex() { return this._tabIndex; }
      set TabIndex(value) {
        const next = String(value ?? "0");
        if (this._tabIndex === next) return;
        this._tabIndex = next;
        this.render();
        starterChanged(this, "TabIndex");
      }
      get LoadOnVisible() { return !!this._lazy; }
      set LoadOnVisible(value) {
        const enable = asBoolean(value);
        if (this.LoadOnVisible === enable) return;
        if(enable && !this._lazy) this._loaded=false;
        this._lazy = enable;
        if (!enable) {
          clearTimeout(this._timeout);
          this._busy = this._dirty = false;
          this._warning = "";
        }
        this.observeSchedule();
        this.render();
        starterChanged(this, "LoadOnVisible");
      }
      observeSchedule() {
        if (this._observer) this._observer.disconnect();
        if (!this.isConnected || !this._lazy) return;
        this._observer = new IntersectionObserver(entries => {
          this._inView = entries[entries.length - 1].isIntersecting;
          this.requestSchedule();
        });
        this._observer.observe(this);
      }
      requestSchedule() {
        if (!this._lazy || !this.isConnected || !this._inView || this._loaded || this._busy ||
            !this.getClientRects().length || getComputedStyle(this).visibility === "hidden") return;
        this._busy = true;
        this._warning = "Loading activities…";
        this.render();
        this._watchRequest();
        this.dispatchEvent(new Event("LoadRequested"));
      }
      _watchRequest() {
        clearTimeout(this._timeout);
        this._timeout = setTimeout(() => {
          this._warning = "The request has not completed. Reload the form before retrying.";
          this.render();
        }, 30000);
      }
      refreshSchedule() {
        if (!this._lazy) return;
        this._loaded = false;
        this._rows = [];
        this.Value = "";
        if (this._busy) this._dirty = true;
        this.render();
        this.requestSchedule();
      }
      connectedCallback() {
        super.connectedCallback();
        this.render();
        if (this._busy) this._watchRequest();
        this.observeSchedule();
      }
      disconnectedCallback() {
        if (this._cancelStyles) {
          this._cancelStyles();
          this._stylesReady = null;
          this._rendering = false;
        }
        if (this._observer) this._observer.disconnect();
        clearTimeout(this._timeout);
        this._inView = false;
        super.disconnectedCallback();
      }
      attributeChangedCallback(name, oldValue, newValue) {
        if (oldValue === newValue) return;
        super.attributeChangedCallback(name, oldValue, newValue);
        const properties = {value: "Value", width: "Width", height: "Height", isvisible: "IsVisible", isenabled: "IsEnabled", isreadonly: "IsReadOnly", tabindex: "TabIndex", loadonvisible: "LoadOnVisible"};
        if (properties[name]) this[properties[name]] = newValue;
      }
      render() {
        if (!this.isConnected || this._rendering) return;
        this._rendering = true;
        if (!this._shadow) this.ensureShadow();
        if (!this._stylesReady) this._stylesReady = starterLoadStyles(this, this._shadow);
        const pending = this._stylesReady;
        pending.then(ready => {
          if (this._stylesReady !== pending) return;
          this._styleFailure = !ready;
          this._draw();
        });
      }
      _draw() {
        if (!this.isConnected) { this._rendering = false; return; }
        for (const child of Array.from(this._shadow.children)) {
          if (!(child.tagName === "STYLE" && child.hasAttribute("data-id"))) child.remove();
        }
        if (this._styleFailure) {
          const warning = document.createElement("p");
          warning.setAttribute("role", "status");
          warning.textContent = "Control styles could not be loaded. Refresh this page.";
          this._shadow.append(warning);
        }

        const node = (tag, cls, text) => {
          const el = document.createElement(tag);
          if (cls) el.className = cls;
          if (text !== undefined) el.textContent = text;
          return el;
        };
        const board = node("section","board");
        board.setAttribute("aria-label","Activity schedule");
        board.setAttribute("aria-busy", String(!!this._busy));
        this._shadow.append(board);
        try {
          const day = 86400000;
          const date = value => {
            const iso = String(value ?? "").slice(0,10);
            if (!/^\d{4}-\d{2}-\d{2}$/.test(iso)) return NaN;
            // K2 can override Date.parse to return a Date object.
            const d = new Date(iso+"T00:00:00Z").getTime();
            return Number.isFinite(d) && new Date(d).toISOString().startsWith(iso) ? d/day : NaN;
          };
          const ids = new Set();
          const rows = this.Data.map(r => {
            const val = name => r?.[name]?.Value ?? r?.[name] ?? r?.[name.toLowerCase()];
            return {id:String(val("ActivityId") ?? ""), name:String(val("TaskName") ?? "").trim(),
              group:String(val("CaseId") ?? ""), start:date(val("StartDate")), end:date(val("EndDate")),
              percent:Number(val("Progress")), finished:/^(completed|cancelled|canceled|skipped)$/i.test(String(val("StageStatus") ?? ""))};
          }).filter(r => {
            if (!r.id || ids.has(r.id) || !r.name || !(r.end >= r.start) ||
                !(r.percent >= 0 && r.percent <= 100)) return false;
            ids.add(r.id);
            return true;
          }).sort((a,b)=>a.start-b.start || a.end-b.end);
          const fmt = new Intl.DateTimeFormat(this.closest("[lang]")?.lang || undefined,{timeZone:"UTC",day:"numeric",month:"short",year:"numeric"});
          const label = n => fmt.format(n*day);
          // An optional server-supplied business date keeps simulated calendars and the schedule in sync.
          const firstItem=this.Data[0];
          const clock=date(firstItem?.CalendarDate?.Value ?? firstItem?.CalendarDate ?? firstItem?.calendardate);
          const today = Number.isFinite(clock) ? clock : Math.floor(Date.now()/day);
          const late = r => !r.finished && r.end < today && r.percent < 100;
          const summary = node("header");
          summary.append(node("strong",null,"Activity schedule"),node("span","count",rows.length+(rows.length===1?" activity, ":" activities, ")+rows.filter(late).length+" overdue"));
          board.append(summary);
          if (this._lazy) {
            const refresh = node("button","refresh","Refresh schedule");
            refresh.type = "button";
            refresh.disabled = this._busy || !this._isEnabled;
            refresh.tabIndex = Number(this._tabIndex) || 0;
            refresh.onclick = () => this.refreshSchedule();
            summary.append(refresh);
          }
          const invalid = this.Data.length-rows.length;
          if (this._warning || invalid) {
            const message = node("p", "notice", this._warning || invalid+" invalid or duplicate rows omitted.");
            message.setAttribute("role", "status");
            board.append(message);
          }
          if (!rows.length) { if (!this._busy) board.append(node("p","empty","No scheduled activities to display.")); }
          else {
            const first = rows[0].start, last = Math.max(...rows.map(r=>r.end));
            const span = last-first+1;
            const axis=node("div","axis");
            axis.append(node("span",null,label(first)),node("span",null,label(last)));
            board.append(axis);
            const scroll=node("div","scroll");
            scroll.tabIndex = this._isEnabled ? Number(this._tabIndex) || 0 : -1;
            scroll.setAttribute("role","region");
            scroll.setAttribute("aria-label","Tasks by start date");
            board.append(scroll);
            for (const r of rows) {
              const row=node("button","task"+(late(r)?" late":""));
              row.type="button";
              row.disabled = !this._isEnabled || this._isReadOnly;
              row.tabIndex=Number(this._tabIndex)||0;
              row.setAttribute("aria-pressed",String(this.Value===r.id));
              const caption=node("span","caption");
              const dates=label(r.start)+" – "+label(r.end);
              caption.append(node("b",null,r.name+(r.group?" (#"+r.group+")":"")),node("small",null,dates));
              const track=node("span","track");
              track.setAttribute("aria-hidden","true");
              const bar=node("span","bar");
              bar.style.insetInlineStart=(r.start-first)*100/span+"%";
              bar.style.width=(r.end-r.start+1)*100/span+"%";
              const progress=node("span","progress");
              progress.style.width=r.percent+"%";
              bar.append(progress);
              track.append(bar);
              if(today>=first && today<=last){
                const marker=node("span","today");
                marker.style.insetInlineStart=(today-first+0.5)*100/span+"%";
                marker.title=(Number.isFinite(clock)?"Business date":"Today (UTC)")+" "+label(today);
                track.append(marker);
              }
              row.append(caption,track,node("span","amount",r.percent+"%"+(late(r)?" overdue":"")));
              row.addEventListener("click",()=>{
                if (!this._isEnabled || this._isReadOnly || this.Value===r.id) return;
                this._value=r.id;
                for (const b of scroll.children) b.setAttribute("aria-pressed",String(b===row));
                starterChanged(this,"Value");
                this.dispatchEvent(new Event("Changed"));
              });
              scroll.append(row);
            }
          }
        } catch {
          board.replaceChildren(node("p","notice","Schedule unavailable. Refresh the form or use the activity list."));
        } finally {
          this._hasRendered=true;
          this._rendering=false;
          this.dispatchEvent(new Event("Rendered"));
        }
      }
    });
  }
}());
