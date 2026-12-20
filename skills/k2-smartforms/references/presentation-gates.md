# SmartForms presentation checks

## Journeys

Use [guidedJourney](journey.md) for 3–7 meaningful screens. Each screen needs a short step label, title, purpose and native read-only Data Label for progress. Reserve Progress for View controls. Persist complete DisplayValue, NameValue and Value Boolean triples for LiteralVal=false and initial review panel IsVisible=false. Never leave NameValue empty.

Back preserves data. Continue validates before Focus. Put the last child on the penultimate save screen. Reveal review only after persistence and Read. Use exactly one final action. Pair workflowStartButton with submit for a real workflow or completionButton with complete for a truthful draft confirmation. Keep Back and Pre-fill in left-aligned native cells and primary actions on the right. Never start from Save Draft.

## Layout and binding

- [Worklist and tabs](tabs-search.md) cover list/details/My Tasks and listClickTabNavigation. Give each View a title or documented untitledViews exception. Use [responsive capture layout](form-layout.md), task sections, help for policy choices and native WrapText. Verify singleLineProperties and email render as TextBoxes.
- Store transient values in tblDebug Data Labels. For hiddenProperties retain bound ViewField IDs in method mappings. Remove dedicated capture rows or corresponding columns across all four editable-list templates. Omit ShowAddRow entirely to disable the add-row link. Stage rows via Add. Use defaultValues for literal Create inputs.
- For test Pre-fill, check placement on the first physical guided screen or last visible ordinary panel. Exercise bounded values, declared lookups and manual exceptions such as uploads or custom patterns requiring validations[].example. Track enabled helpers as go-live blockers. Disable explicitly with disabledReason, reconcile and verify absence before production.
- Use useLegacyTheme=false even without custom styling. Keep required theme metadata. Verify [profile and framework](dashboard-design.md) selections, exact header/footer placement and initialization order per Form. Reconcile redundant dependencies without deleting shared assets.

## Visuals

Use [capture View projections](visual-controls.md) for parameterless charts, one-row metricCards and read-only lifecycleTrackers. Test empty states. Add companion Lists only for an actual table requirement. For a registered component use one bounded View body, actual View Init for scoped List data and View-owned event actions. Avoid synthetic Initializing events. Check Designer hydration and authenticated Runtime behavior.
