# Designer rules and measurement

Start with native Modern controls. Use responsive tables, grouped sections, clear labels and aligned actions. Set capture `semanticButtons: true` for Designer ButtonStyle choices including destructive Delete, quiet secondary actions and a main save. Reserve branding, decorative CSS and scoped edit warnings for a Style Profile. A label script requires individual review. The builder's `-NativeLayoutOnly` skips the service-case profile. Check tab placement and unsaved edits separately in that mode.

## Conditional capture

```json
"conditionalFields": [
  {"property":"CategoryCode","value":"Complaint","target":"Remedy",
   "requiredWhenVisible":true,"whenHidden":"retain"}
]
```

Initialize and reevaluate the label and control on source change. Use simple independent targets. Prevent chains, cycles and conflicting visibility rules. Validate the visible requirement before writing and enforce it again at the service. Retention can submit a hidden value. Exclude sensitive values or handle them explicitly on the server. Test initial load, both transitions, failed validation, save and reopen.

## Conditional sections and live totals

Use the following fields on a capture View. List all visible properties exactly once in sections in the same order as the View. Include the driver outside the conditional section.

```json
{
  "sections": [
    {"title":"Equipment","properties":["FamilyCode","Units","UnitCost"]},
    {"title":"Delivery","subtitle":"Where should we send it?",
     "properties":["DeliverySite","DeliveryNote"],
     "visibleWhen":{"property":"FamilyCode","value":"Mobile",
       "requiredWhenVisible":["DeliverySite"],"whenHidden":"retain"}}
  ],
  "calculatedFields": [
    {"name":"EstimatedTotal","label":"Estimated total",
     "operation":"Multiply","left":"Units","right":"UnitCost"}
  ]
}
```

One native If/Else per section on Init and OnChange controls the heading, subtitle, labels and editors. Keep separate help outside. Reject overlapping targets and chained visibility. Test an initially hidden section and both transitions after invalid input. Retention includes hidden values in writes. Do not depend on it for privacy or authorization.

Use Multiply, Add or Subtract on two always-visible editable number fields. The result is a native unbound Data Label. Blank numeric inputs can evaluate to zero. Check re-entry after Tab, fractions, precision and locale. Use server calculations for persistence and approval thresholds.

## Filter a dependent dropdown

Copy the [quotation assets](../assets/quotation/quote-forms.json) with sibling SQL manifest and schema into a fresh project. Replace QLX consistently with a reserved code, bind the environment, plan and deploy SQL before Forms. The schema is for first creation. Confirm live method names and the active Modern theme.

Use `cascade.reloadOnChange: true` on the child of a required capture dropdown. Join the parent value to a filterable child List property. Allow an empty child selection and enforce required input on save. Metadata alone may leave stale choices. Clear the child before the filtered call. Test auto-selection, no rows, failure and rapid changes. For a three-level dependency, repeat reloadOnChange on the next child with an empty option. Intermediate and final selections clear when the family changes. A nested control remains disabled until its parent is populated and its filtered query returns. Supply cascade.pendingText to enable the same guard for a direct child and provide a localized retry hint. Test a failed read and reselect a different parent. This guard provides feedback and does not catch transport exceptions. Enforce every pair with a composite foreign key. Verify three units at 12.35 return 37.05 through QuotedTotals. Keep computed columns off generic CRUD targets. Recalculate persisted totals server-side.

## Optimization follows correctness

Develop sequentially. Keep writes and dependent calls ordered. Consider parallel independent reads only during optimization after measuring this app. Compare request count and time to usable data. Inject failure in each branch and check partial results, visible error, retry and stale responses. Preserve order if any check fails.

Defer eligible expensive secondary tab reads after testing first use and invalidation. First-expansion reads for collapsed read-only Views and narrower projections each require application-specific measurements. Preserve keys, sort and rule inputs, required validation, workflow state and unsaved edits. Compare warm and cache-disabled runs. Check keyboard navigation, direct links and programmatic focus.

## Attachments

Choose the UI per application. Discuss inline controls, a linked list and upload subview, or a protected repository based on ownership, multiplicity, lifecycle and storage. No layout is presumed. Verify the parent key, upload limits, retry, quarantine, authorized download and delete, cleanup and cross-user denial. Test the actual browser control separately from service round trips.
