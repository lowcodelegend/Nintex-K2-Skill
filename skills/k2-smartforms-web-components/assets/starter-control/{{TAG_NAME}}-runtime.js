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
    if (!control.ControlType) control.ControlType = "{{TAG_NAME}}";
    if (!Array.isArray(control.RuntimeStyleFileNames) || control.RuntimeStyleFileNames.length === 0) {
      control.RuntimeStyleFileNames = ["{{TAG_NAME}}-runtime.css"];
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

  if (!window.customElements.get("{{TAG_NAME}}")) {
    window.customElements.define("{{TAG_NAME}}", class StarterRuntimeControl extends K2BaseControl {
      constructor() {
        super();
        this._value = "";
        this._width = "100%";
        this._height = "64px";
        this._isVisible = true;
        this._isEnabled = true;
        this._isReadOnly = false;
        this._tabIndex = "0";
        this._rendering = false;
        this._stylesReady = null;
      }
      static get observedAttributes() {
        return ["controlstyle", "name", "controltype", "value", "width", "height", "isvisible", "isenabled", "isreadonly", "tabindex"];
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
        const next = dimension(value, "64px");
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
      connectedCallback() { super.connectedCallback(); this.render(); }
      disconnectedCallback() {
        if (this._cancelStyles) {
          this._cancelStyles();
          this._stylesReady = null;
          this._rendering = false;
        }
        super.disconnectedCallback();
      }
      attributeChangedCallback(name, oldValue, newValue) {
        if (oldValue === newValue) return;
        super.attributeChangedCallback(name, oldValue, newValue);
        const properties = {value: "Value", width: "Width", height: "Height", isvisible: "IsVisible", isenabled: "IsEnabled", isreadonly: "IsReadOnly", tabindex: "TabIndex"};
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
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = this._value || "{{DISPLAY_NAME}}";
        button.disabled = !this._isEnabled || this._isReadOnly;
        button.tabIndex = Number(this._tabIndex) || 0;
        button.addEventListener("click", () => {
          if (this._isEnabled && !this._isReadOnly) this.dispatchEvent(new Event("Clicked"));
        });
        this._shadow.append(button);
        this._hasRendered = true;
        this._rendering = false;
        this.dispatchEvent(new Event("Rendered"));
      }
    });
  }
}());
