# SmartForms design checks

For journeys, visuals and themes see [presentation gates](presentation-gates.md).

- Prefix owned names `CODE.` and retain the exact sanitized SmartObject identifiers. Put ordinary artifacts under Views and Forms, managed lookups and matrices under Admin\Views and Admin\Forms.
- Validate the management label independently of Runtime and SQL identity. For anonymous Calendar on build 5.1020.26118.1 or earlier, [probe the exact defect](anonymous-calendar-runtime.md) before applying a versioned workaround. Never log tokens or broaden handler access.
- Declare [lookupControls and lookupRequiredProperties](lookups.md) for selectable controlled values, including CountryCode and CountryId. Use enterprise Country or the SQL skill ISO catalog. Each dropdown needs one control-scoped association and one initialization List rule. Preserve List actions with ControlID. Validate the entire bounded lookup domain against SQL constraints, up to 10,000 values. Provide admin maintenance for business-owned vocabularies.
- Map formConstraints and named sourceConstraint into [validations](validation.md). Check required input, length, patterns, numeric limits and consent via mustBeTrue. Verify the persisted message and pattern GUID. Checkboxes accept false under IsRequired alone.

## Master-detail failures

Read [detail design](detail-design.md) before repairing rules. Keep a capture master and every editable capture-list child under form.masterDetail.details. The Form owns validation, synchronous View calls, key transfers, navigation and feedback. Views own methods. Validate immediately before Create or Update. Create must Read the new row before child persistence to hydrate defaults. Each detail Save handles Added, Changed and Removed. Run filtered child Load after every nonblank master Read. Show review only after successful persistence and review Read.

For Designer hydration failures verify the saved rules even if server analysis passed.

- Invoke dedicated SourceType=Rule seams. Keep View event locations named and Handler Location lowercase `view`. Never copy a View method into a local Form rule.
- Put a System event immediately before each synthetic button's user OnClick. Use AdvancedCondition at Form location with SourceInstanceID on the source Item. Omit condition InstanceID.
- Use one blank-key IfLogicalHandler and an unconditional native ElseLogicalHandler (Type=Else). A sibling nonblank condition can execute Update immediately after Create on modal resume.
- Before upgrading pre-0.35 Forms regenerate the owned master-detail Form. For pre-0.33 Views repair their identity-preserving seams first. Reconcile can restore handlers only when those seams exist.
