# Guided journeys

## Guided journeys

Add `guidedJourney` when the tabs are deliberate screens in one initiation task:

```json
"guidedJourney": {
  "title": "Report a concern",
  "description": "Complete each screen, save the draft, then review and submit.",
  "validateOnContinue": true,
  "backButtonText": "Back",
  "continueButtonText": "Continue",
  "steps": [
    {
      "code": "DETAILS",
      "label": "Case details",
      "title": "What happened?",
      "description": "Describe what happened and provide the relevant context.",
      "tab": "Case Details",
      "advance": "continue"
    },
    {
      "code": "EVIDENCE",
      "label": "Evidence",
      "description": "Add supporting records that will help the case team.",
      "tab": "Evidence",
      "advance": "save"
    },
    {
      "code": "REVIEW",
      "label": "Review",
      "description": "Check the complete case before submitting it.",
      "tab": "Review & Submit",
      "advance": "submit"
    }
  ]
}
```

A guided journey has 3–7 steps, maps every Form tab exactly once in the same order, and cannot contain a Worklist. Codes, tabs, and labels are unique; descriptions are mandatory. Optional `title` separates the content-card question/action heading from the shorter stepper `label`; when omitted the plain fallback retains `Step N of M: <label>`. Every step before the final two uses `advance: "continue"`, the penultimate step uses `save`, and the final step uses `submit` for workflow mode or `complete` for workflow-free mode. The Save step must contain the final declared master-detail child so the generated `btnSave` is physically on that screen.

The CLI adds the journey title/description, one native read-only Data Label containing `Step N of M: <label>`, the screen title, and the screen description to every tab. This keeps the Form understandable if a selected Style Profile fails open. K2's native `Progress` control remains the View-level lifecycle control; installed metadata marks it `UnavailableOnFormLevel`, so guided Forms must not contain it. A generated Back button performs only a native Form `Focus` action. A generated Continue button first runs `ValidationGroupForEvent` when it exists, with invisible, disabled, and read-only controls ignored, then focuses the next tab. Save and the selected final action retain their owned rules rather than receiving duplicate Continue actions. A review tab hidden until Save stores the Boolean Panel `IsVisible` property with matching `DisplayValue`, `NameValue`, and `Value`; never omit or empty one representation because the server authoring round trip accepts it while the browser Designer Boolean editor does not. Native Table Cell alignment is inferred from role: Back is left; Continue, Save, workflow-free Finish, and workflow Submit are right. This is deliberately implicit because these generated actions have fixed semantics. Verification checks installed Form-control availability and Boolean-property metadata plus the exact stored `<Styles><Style IsDefault="True"><Text><Align>…` contract in addition to title/description, progress text, placement, K2 system/user event hydration, validation-before-focus ordering, Save placement, and final-action placement.

For a workflow-free iteration, replace the final step's tab/description as appropriate, set its advance to `complete`, omit `workflowStartButton`, and add:

```json
"completionButton": {
  "name": "btnFinishDraft",
  "text": "Finish",
  "tab": "Review & Finish",
  "messageTitle": "Draft complete",
  "messageBody": "Your draft is saved. It has not been submitted."
}
```

The final step must match `masterDetail.review.tab` and the selected final button's tab. Exactly one of `workflowStartButton` and `completionButton` is required. Final `submit` belongs only to the workflow button; final `complete` belongs only to the completion button. The completion rule performs no business submission—the penultimate Save already persisted and loaded the draft—and exists so iterative delivery has a truthful, testable ending rather than an inert Submit button. Verification checks its placement, primary style, system/user event hydration, and exact confirmation message.
