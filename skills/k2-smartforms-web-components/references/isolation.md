# CSS and page isolation

[Nintex Management](https://help.nintex.com/en-US/nintexautomation/userguide/current/Content/K2-Management-Site/CustomControls/CustomControlsManagement.htm) requires the manifest tag in each selector. Even a CSS file meant for a shadow root may be linked into the Designer document. On the tested 5.9 environment, two Gantt stylesheets changed unrelated divs on the landing page. Each could cause the failure alone.

## Designer preview

Use light DOM, static sample content and the external design stylesheet. Keep rules under the actual tag. The only wrapper exceptions are the exact responsive sizing selectors in the [Control Dojo responsive guide](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Responsive%20Controls.md). Omit them when unnecessary. Never generalize the attribute match.

```css
#pgWizard .form-control[customtag="orders-chart"] { display:block; width:100%; max-width:none }
.controlwrapper[customtag="orders-chart"] { width:100%; max-width:none }
orders-chart { display:block; max-width:100% }
orders-chart > .preview,
orders-chart > .preview p { box-sizing:border-box }
```

Render into a child you own. Use textContent for text. Avoid touching the host application's document, K2 wrapper classes, global prototypes, head, body or style registry. Keep code in an IIFE and guard registration with customElements.get. Follow [script references](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Script%20References.md). Never fetch business records while previewing.

## Runtime

With Shadow DOM, use [tag-qualified host selectors](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Selectors/:host_function). Repeat the anchor on each selector in a list and every conditional rule.

```css
:host(orders-chart) { display:block; container-type:inline-size }
:host(orders-chart) .item,
:host(orders-chart) button { color:var(--icon-base-color, #15314c) }
@container (max-width: 600px) {
  :host(orders-chart) .item { padding:8px }
}
```

Keep light DOM Runtime CSS rooted at the control tag. Consume documented Dynamic theme variables with accessible fallbacks. Leave the theme definitions to the style profile. See [style integration](https://github.com/k2workflow/Control-Dojo/blob/main/docs/Style%20Integration.md).

On the tested build K2 cached the first shadow stylesheet by filename across different control tags. Use `orders-chart-runtime.css` in the manifest, loader fallback and placement. K2 can persist filenames in checked-in View XML. For existing placements preserve old resources during migration, keep compatibility CSS scoped and give the shadow loader only the unique file. Verify both load orders. Avoid renaming files under live consumers.

## Skill safeguards

The offline parser checks every packaged CSS file. It accepts the anchors above, media, container, supports, starting-style and tag-prefixed keyframes. Flatten nested selectors. Avoid sibling escapes, global at-rules, imported CSS, remote styles, plain host selectors, universal resets and selectors anchored only on a class. Designer wrapper exceptions are limited to the shown values. Static checks cover common JS injections and static SVG icons. They cannot prove arbitrary code harmless. Review dependencies and run the browser checks.
