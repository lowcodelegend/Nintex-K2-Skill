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

  if (!window.customElements.get("{{TAG_NAME}}")) {
    window.customElements.define("{{TAG_NAME}}", class StarterDesignControl extends K2BaseControl {
      constructor() {
        super();
        this._value = "";
        this._width = "100%";
        this._height = "64px";
        this._isVisible = true;
        this._isEnabled = true;
        this._isReadOnly = false;
        this._tabIndex = "0";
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
        starterChanged(this, "IsEnabled");
      }
      get IsReadOnly() { return this._isReadOnly; }
      set IsReadOnly(value) {
        const next = asBoolean(value);
        if (this._isReadOnly === next) return;
        this._isReadOnly = next;
        starterChanged(this, "IsReadOnly");
      }
      get TabIndex() { return this._tabIndex; }
      set TabIndex(value) {
        const next = String(value ?? "0");
        if (this._tabIndex === next) return;
        this._tabIndex = next;
        starterChanged(this, "TabIndex");
      }
      connectedCallback() { super.connectedCallback(); if (this._preview?.parentElement !== this) this.render(); }
      disconnectedCallback() { super.disconnectedCallback(); }
      attributeChangedCallback(name, oldValue, newValue) {
        if (oldValue === newValue) return;
        super.attributeChangedCallback(name, oldValue, newValue);
        const properties = {value: "Value", width: "Width", height: "Height", isvisible: "IsVisible", isenabled: "IsEnabled", isreadonly: "IsReadOnly", tabindex: "TabIndex"};
        if (properties[name]) this[properties[name]] = newValue;
      }
      render() {
        if (!this.isConnected) return;
        if (!this._preview || this._preview.parentElement !== this) {
          this._preview = document.createElement("div");
          this._preview.className = "k2-design-preview";
          this.append(this._preview);
        }
        this._preview.textContent = this._value || "{{DISPLAY_NAME}}";
        this._hasRendered = true;
        this.dispatchEvent(new Event("Rendered"));
      }
    });
  }
}());
