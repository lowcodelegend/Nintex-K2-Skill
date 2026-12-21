# Style native Lists without losing behaviour

Choose the [native settings and editor](../../k2-smartforms/references/list-experience.md) first. Confirm the no-profile layout, validation, saved searches, sort order and every page. Remove unwanted controls with List and Form properties. Use the Style Profile for colour, space, wrapping, focus and contrast.

The [workspace CSS](../assets/workspace/workspace.css) and [guarded script](../assets/workspace/workspace.js) are a tested starting point for K2 Five. Generate a project copy with `scripts/New-K2WorkspaceProfile.ps1`. It replaces the namespace, writes the colour adapter and hashes the files. Review paths and the project header contract before adopting elsewhere. Never edit installed theme files. Scope selectors to a single Runtime project with a Designer exclusion. Skip other pages and embed hosts unless separately reviewed. Preserve native hit testing, events, labels, tab order, invalid states and designer hydration.

| Area | How to adapt |
|---|---|
| Personal filters and Quick Search | Inside `.grid-toolbars .filterContainer`, wrap `.filterChosen` and `.quickSearch` independently. Give `.filterLabel` its own line and flexible widths to `.searchDdl` and `.filterTxt`. Keep Configure and Apply reachable. These widgets have fixed default widths. Hidden overflow can mask off-screen inputs. |
| Custom tools | Keep label, named textbox, Find, presets and reset together. Use the native search, filter and refresh icons. Check clear/reset on a second execution. Preserve the toolbar if it contains a label or control next to a hidden tblDebug. |
| Pager | Scope to `.grid-footer .toolbar-wrapper:has(.grid-paging-control)`. The default wrapper can be zero-width and positioned halfway across the grid. Restore normal positioning and full width, then center the existing children with flex. Keep paging-first, paging-left, page input, paging-right, and any available paging-last and totals. Preserve disabled, hidden, hover and focus states. Leave keyboard behaviour to K2. |
| Wide grids | Keep posted data and header together inside `.grid-body`. At small widths give `.grid-column-headers` and `.grid-body-content` matching minimum widths and one horizontal scroll surface. Keep native toolbars and page controls in the visible column. Test both axes, sorting and inline editing with the actual theme. |
| Panel names | Prefer native blank title plus non-collapsible instance for self-labelled sections. Preserve meaningful titles and collapse controls elsewhere. Never globally hide panel headers or suppress a route back to the master list. |

## Choose by task

Keep comparable data in a table. Read [the workspace presentation](../assets/workspace/presentation.js) and [its CSS](../assets/workspace/presentation.css) when adapting one. The enhancements apply to the generated read-only Register and Inbox. Use explicit mappings per View, including locale variants. Confirm headings and fields before enabling a layout. Check again on native list replacement. Unknown structures keep native behaviour.

- Give the subject extra space. Reduce central columns as the container narrows. Keep reference, subject, due date and status at the edges. Provide All columns and a way back. Preserve sort, keyboard selection, identity and reachable pages. Keep editable inputs and validation visible.
- Near search, group short [chart filters](../../k2-smartforms/references/dashboard-design.md) by their own field. Discover the source View, control and keyboard route from Form rules. Read options from complete, authorized summary lists. Never use the first page of a paged result. Keep unrecognized or incomplete lists native.
- Key choices by the chart and original value. Display the field even when the picker is closed. Delegate to the native ListClick. Synchronize with K2 after pointer, keyboard, search and Reset. Translate headings separately from data. Check identical values in two groups, long options, RTL, phone width and fallback with scripts blocked.
- Put recent updates beside the most useful charts. Keep the feed newest first, recipient-scoped, collapsible and bounded. Each event opens its record. Keep tasks separate. Preserve the original K2 rows. Avoid accent stripes, repeated banners, middot separators and copied card grids.
- Cards work when a person reads one item at a time and acts on it. Show a stable title, the decision and one primary action. Test long text, touch, keyboard, RTL, paging, empty and selected states. If a card only rearranges arbitrary cells, choose the table.

## Acceptance

- Check the approved browser at 1366, 768, 375 and 320 CSS pixels. Inspect button and input bounds against their containing grid as well as document width. Compare header and cell coordinates at both ends of horizontal scroll. Use visible keyboard focus, readable colours and forced colours. Retest after an AJAX refresh and a resize.
- Test empty, one-page and multi-page results with unique synthetic identifiers. Exercise search, clear, a saved personal filter in two accounts, ascending and descending sort, next, previous, first and last boundary. A disabled pager alone proves little.
- Inspect a native project first. Reconcile only the project Forms. Verify IDs, profile consumers, asset order, hashes, live rendering and operation with the optional script blocked. In the shared register, run `Inspect` with `-Confirm` to additionally seed and restore a disposable page set. Check the separate store again. Keep production evidence read-only.
- Capture sanitized screenshots. A sampled contrast ratio or focus check does not establish WCAG conformance. Recheck selectors after K2 upgrades.

## Narrow headers

At 320px test the project badge and title independently of the pager. A shrinking badge can wrap while the page still fits. Keep a three or four letter code together and allow the title to wrap. The workspace stacks them below 360px. Check long labels and the filter actions with keyboard focus and forced colours. Recheck another project and Designer for unintended changes.
