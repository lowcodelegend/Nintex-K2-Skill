# SmartForms design guide

- [Master-detail design](detail-design.md)
- [Properties and control selection](property-design.md)
- [Dashboards, lifecycle and shared frameworks](dashboard-design.md)
- [Capture layout, validation, rule state and Worklist](input-design.md)
- [Categories, dependencies and List searches](maintenance.md)

## Typed Form authoring

For new Forms, use the SDK object model before calling `ToXml()`. The generator sets legacy theme mode and Style Profile references through the Form control's typed property collection. It uses typed panel and area collections for flat and tabbed layouts and typed Focus actions for list-click tab navigation when the Form has no common header, workflow start button, guided journey, or native Worklist tab.

The remaining generators still edit some serialized definitions. Replace those edits by feature and verify that SDK serialization preserves the generated layout, rules, and unrelated control properties. For existing Form reconciliation, verify a representative definition round-trip before changing the write path. The SDK omitted empty default styles in a Workflow Action Form, added a RenderVersion attribute to some older Forms, and reordered Translations and States in one Form.

## CRUD shape

Use a capture view for one record and a list view for browsing. For compact administration pages, place the editor before the list in a no-tabs form. For ordinary workflow applications, prefer a tabbed shell with the list first, details second, and an optional My Tasks Worklist tab. Enable:

- `load-form-list-click` to load the selected list row into the editor;
- `refresh-list-form-submit` to refresh after create/update;
- `refresh-list-form-load` to refresh when the form opens.

The standard workflow shell is:

1. `<Entity plural>` — the List view;
2. `<Entity> Details` — the capture/edit view;
3. `My Tasks` — the native K2 Worklist control when the application should surface the current user's tasks.

When the list and editor are on different tabs, add `listClickTabNavigation` from the list view to the details tab. The CLI appends a native synchronous `Focus` action to the generated `ListClick` rule after its SmartObject `Read` action, and verification enforces that order. Use this by default for list/detail workflow shells and other drill-in UX; omit it when row selection is intentionally background-only or the user must remain on the list.

## View titles on forms

Give every view instance a concise title that describes what the user sees or does, such as `Requests`, `Request Details`, or `Approval Rules`. The CLI defaults the K2 AreaItem `Title` property to the view name; use `form.viewTitles` to remove technical prefixes and generator-oriented suffixes from the visible text. A tab label does not automatically replace the embedded view title.

Suppress a title only when it would be genuinely redundant or interfere with an intentional composition. Declare that exception in `form.untitledViews` with a non-empty reason so the omission is reviewable. Do not suppress titles merely because the generator previously left them blank.

For capture views, select the SmartObject's Create, Read, Update, and Delete methods. For list views, set the parameterless List method as `defaultListMethod`.
