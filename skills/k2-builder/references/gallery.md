# Examples and design selection

Use one [catalogue](../assets/examples/gallery/index.html) to choose a visual target and an implementation starter independently. Use [the index](../assets/examples/gallery/patterns.json) to retrieve just the relevant desktop or phone picture. Each entry describes a user, question, layout and comparison check. These are original static design studies. Do not assume equivalent native controls exist.

## Discovery

Read the request and infer the most frequent visitor, their next decision and the volume of work. For an unspecified POC, offer a demo with synthetic data, a small role matrix and optional language switching. Confirm target, memberships and script approval before live changes. Preserve explicit production intent. For data-first requests ask whether a complete app will follow. Capture presentation decisions early without provisioning UI.

Run `scripts/Resolve-K2Application.ps1 -Design FILE -Json`. Use presentationQuestions as optional prompts. Offer the two closest examples as clickable links from examples[].desktop and phone when the choice matters. If the client cannot open local links, show the matching pictures. Avoid a design questionnaire for a precise brief. Choose `applicationDesign.workspace` from the following.

| Choice | Intent | Suggested starter |
|---|---|---|
| personal | Occasional users, new requests and follow-up | [SmartBox register](../assets/patterns/register.json) or [expenses](../assets/patterns/expense-desk.json) |
| pipeline | Coordinators with regular queues or stages | [Case desk](../assets/patterns/investigation-desk.json) |
| operations | Supervisors who need trends, exceptions and deadlines | [Case desk](../assets/patterns/investigation-desk.json) |
| auto | Select from reporting, stages and worklist signals | Check the result against the actual audience |

Pair case, intake and decision pictures with the relevant pages. For custom definitions retain the copyable examples via `scripts/copy-example.ps1 -Name NAME -Destination NEW_DIRECTORY`. Use corporate-workflow for routing, expense-claim for capture, request-management for the transactional model and smartbox-request for native data. Keep the [access sample](../assets/examples/native-access/K2AppAccess.cs) for legacy policy audits. Treat source examples as dependencies to adapt. Never copy credentials, role IDs or production data.

## Layout defaults

Use clear headings and spacing. Skip overlines, accent stripes and dot-separated metadata. Start comparable records with the four-column phone queue. On larger screens restore the middle columns in priority order. Use compact feeds for events and cards for a single decision. Check a real narrow render. Avoid duplicating status totals in a chart and tile strip.

## Demo features

Place [reports and Settings](application-pages.md) by audience and scope. Include [About](about.md) before a selection is required. Match the trial steps to the actual role options, stage plan, sample, labels and attachment policy. Ask for a domain example only if the request lacks one and the choice will affect the walkthrough.

For generated investigation or expense demos with approved profile scripting use `purpose: demo`, `access: roles`, `styleProfile: true`, `customCode: true`. Add `roleSwitcher: superusers` and/or `languages: en-ar` only when wanted. Defaults are off and English. The generator binds the designated synthetic owner to CODE.Superusers in addition to the owner's normal roles. Do not silently enroll others. Grant ordinary operational roles separately. The selector previews pages, never impersonates users, assigns tasks or broadens data rights. Use a second identity for real reviewer work. Superusers alone do not provide application access. Keep this elevation out of production. To run every role from one account, use the [demo role switcher](demo-personas.md) instead.

Choose [native translations](../../k2-smartforms/references/localization.md) for maintained multilingual Forms. The generated demo uses a separate profile catalogue and the connected caller's role result. A client-side choice only routes to existing screens. English and Arabic cover the generated shell and mapped captions. Extend [the catalogue](../../k2-style-profiles/assets/workspace/ar.json) for specific labels. Check right-to-left alignment, long captions, keyboard focus and mixed-direction references. Keep submitted text, identities, document names, task payloads and machine keys unchanged. Plan the native key inventory, import and domain translations separately. The profile switch leaves the K2 locale unchanged.

## Feature-first iteration

Establish one usable native path and a representative dataset. Preview each layout change in one isolated browser tab. Compare the matching reference at desktop and phone width, fix the biggest visible issue and repeat only the affected interaction. Keep authorization, integrity and recovery checks at the boundary of each relevant change. Avoid replaying every role journey or unrelated app for a spacing or caption change.

Once the design settles, publish the approved assets, run full journeys and reconcile stored results. Keep incomplete results explicit. Use [the visual review guide](../assets/examples/gallery/guide.html) separately from the benchmark. Do not grade pixel similarity or infer functional passes from screenshots.

For the styled bilingual or role demo use `Invoke-K2Application.ps1 Features -Directory PROJECT -EnvironmentName ENV -Accounts PRIVATE_MAP -Evidence FOLDER -Confirm`. This focused browser check switches workspaces, tests language restoration and captures RTL screenshots. Use a fresh private folder per run. Keep credentials and screenshots out of source. It neither repeats workflow writes nor qualifies a full release.
