# Manifest and control implementation

The [Control Dojo manifest guide](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Manifest%20Configuration.md) covers resource arrays, properties, types and bindings. Start from a complete generated control.

```powershell
& ./scripts/scaffold-control.ps1 -TagName orders-chart -DisplayName 'Orders Chart' -OutputDirectory ./orders
& ./scripts/new-smartforms-placement.ps1 -Source ./orders -Output ./orders-placement.json
```

## Identity and resources

- Put one UTF-8 manifest.json at the ZIP root. The skill uses lowercase kebab-case with a hyphen and rejects [reserved browser names](https://developer.mozilla.org/en-US/docs/Web/API/CustomElementRegistry/define). K2 on this target derived the registration slug from displayName, so use the same words in the same order.
- Keep displayName, tagName, icon, designtimeScriptFileNames, runtimeScriptFileNames, designtimeStyleFileNames, runtimeStyleFileNames, supports, properties and events. Declare images in imageFileNames. Order dependencies before consumers. Keep leaf filenames unique across directories. Use the full tag prefix even when copying a working component.
- Use separate scripts for preview and live behavior. Reference packaged images with `url("{{logo.png}}")`. Keep CSS external. See [page isolation](isolation.md).
- Keep event and property IDs stable and unique. Spell keys consistently using the scaffold. Use meaningful property labels. Put a custom property on the class with get/set accessors for Designer changes and rule transfers. Use `string`, `bool`, `drop` with dropitems, `int`, or one `listdata`. Prefer string to legacy text. Keep initial values valid even when Designer validation does not check them.

## Standard behavior

Implement the [standard properties](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Standard%20Properties.md) listed in supports. Call base lifecycle callbacks, observe mapped attributes and clean up observers, timers and listeners on disconnect. Handle reconnection and repeated assignments without duplicate events. Implement explicit true/false conversion. Keep TabIndex and ControlExpression in supports only. Expressions require Value.

Set a valid initial Width using an empty value, whole pixels up to 32767, a whole number or a percentage up to 100%. Convert bare pixel counts to CSS units. Test visible, enabled, read-only and keyboard states on the interactive child. Use semantic buttons and inputs, visible focus, logical tab order, accessible names, live status, error text, zoom, forced colors, RTL and long translated labels. See [accessibility](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Accessibility.md) and [localization](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Localization.md).

For a shadow root use `SourceCode.Forms.ControlStyles.loadStyleResources(this, this._shadow)`. Initialize both filename arrays with mode-appropriate defaults. Preserve K2 style nodes on redraw. Bound loader failures and finish rendering usable content with a visible warning. The starter and Gantt show this pattern.

## Data and rules

Use [one listdata property with DataBinding](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Data%20Binding.md). Normalize the array from `listItemsChangedCallback(args)` using `args.NewItems`. Join data in an authorized projection or use separately validated bounded JSON. Keep IDs separate from display labels.

The Gantt expects ActivityId, TaskName, StartDate, EndDate, Progress and optional CaseId. Dates use YYYY-MM-DD and progress spans 0–100. K2 can override Date.parse, so use a UTC constructor, getTime and a calendar round trip. The example caps output at 200 rows. LoadOnVisible sends LoadRequested on first visibility and coalesces refreshes. Wire the actual list action in a View rule. Cascade sources need ParentControl. See [Nintex Designer considerations](https://help.nintex.com/en-US/nintexautomation/userguide/5.9.1/Content/Create/K2Designer/Controls/CustomControl/CustomControls.htm) for rule setup and unavailable data caching.

Call `K2.RaisePropertyChanged(this, "Value")` only after meaningful changes. For the declared user event use `this.dispatchEvent(new Event("Changed"))`. Keep displayname identical to id on this target. Implement [methods](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Control%20Methods.md) via execute(objInfo). Reject unknown method IDs without side effects. For [Form/View validation](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Form%20View%20Validation.md), declare Value and Validate and return a boolean from case-sensitive Validate(). Manifest patterns only help at design time. Enforce business constraints on the server.

Put the generated placement in a capture View's webComponents array. The bundled generator supports one modern control replacing the View body. Keep ordinary bindings available to View-owned rules. Regenerate placement after changing resources.
