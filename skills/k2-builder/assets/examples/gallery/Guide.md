# Choosing a layout for a business application

Bundled design study • fictional facilities service • static visual examples

Start with the question a person brings to the page. Match the role, decision and volume of work before comparing visual details. The screens illustrate alternative compositions. A deployed product should keep the same navigation shell across related pages.

## Six observed ways to organize a home page

| Audience | Lead with | Keep nearby | When to choose something else |
|---|---|---|---|
| Supervisor | Exceptions and near deadlines | Owner, due time, severity and a route to all affected records | No deadlines or interventions to manage |
| Operations analyst | A few comparable measures and a trend | Period, baseline, segment and underlying records | Most visits are to open a single task |
| Coordinator | Stage counts over one queue | Search, age, assignment and a way to clear scope | Stages overlap heavily or occur in parallel |
| Manager | Personal tasks beside team activity | Requests waiting on others and upcoming milestones | A single queue would answer both questions |
| Occasional requester | One next step or an invitation to start | Personal progress, help and a record of previous submissions | High-volume staff need fast scanning |
| Site or portfolio lead | Scope selector and local summary | A register of the selected unit’s assets or people | A user can access only one scope |

These are interpretations of visible layouts. Suggested interactions and mobile adaptations below are design proposals. Screenshots cannot establish runtime behavior, authorization, accessibility or implementation technology.

## Layout and interaction patterns worth trying

### Navigation and identity

1. Use a compact top bar for a short set of destinations. A persistent left rail suits a larger collection of work areas with counts. Keep one identity and role display.
2. Separate app destinations, record sections and anchors within a long page. A right-side contents rail earns its width only when users routinely jump between distant sections.
3. Give a cross-cutting task queue a badge. Reserve notifications for informational updates. Avoid making both look like urgent tasks.
4. Separate personal, team and administration views when the work differs materially. A role selector may change the view only within effective permissions.
5. Use scoped navigation for site, category or portfolio. Keep the selected scope in the heading and apply it to totals, lists and exports together.

### Dashboard composition

6. Place the period and primary action near the heading. Specify whether each number is a current balance or a change over time.
7. Use compact summary tiles for distinct decisions. A due-soon queue can be more useful than a second chart row.
8. Pair a distribution with a trend only when each answers a different question. Use comparable axes and aligned plot areas. Collapse a single-category breakdown into a count.
9. Give a filtered segment the same layout as the whole portfolio. Keep a visible way back. Show what changed when no results remain.
10. Let users open the affected records from a number. Provide a text route to the same results for keyboard users. Avoid redundant status widgets.

### Registers, record context and editors

11. Keep comparable records in rows. As space narrows, drop lower-priority central columns first. Keep reference, title, due date and status. Give people a way to see every column. Reserve compact two-line items for updates and cards for decisions that need a narrative and a clear action.
12. Use a side preview for fast inspection while preserving queue position. Move long, multi-step work to a dedicated page. On a phone, replace a narrow drawer with a full-width view.
13. Use a compact dialog for one contained operation. Keep action buttons together and return focus to the initiating row. Use inline editing for repeated low-risk changes.
14. Keep case identity present when changing sections. Place read-only facts in a label/value layout. Explain what is waiting on whom.
15. Distinguish the aggregate stage filter from one record’s journey. Show completed, current and upcoming steps in words. Group concurrent paths explicitly. Use a timeline for actual events.
16. Show supporting files where the decision happens. Pair filenames with version or date. Place Add file in the collection header and reveal replacement or withdrawal only for an eligible selection.
17. Give conditional questions and validation a clear relationship to the field. Keep optional fields quiet. Put the final action after dependent sections in reading order.
18. Put decision evidence and choices together. Name the consequence, require reasons when relevant and confirm high-impact actions. Avoid preselecting approvals.
19. Offer process guidance in context. Show policy, owner, revision and steps in a drawer or linked page. Preserve the user’s place when guidance closes.
20. Keep recommendations distinguishable from verified evidence. Show supporting sources and allow correction. Retain human control over consequential actions.
21. For configuration screens, let users select an item in a list or diagram and edit its settings alongside it. Keep configuration separate from operational decisions.
22. Treat generated documents as a distinct reading surface with a clear return route, issue date and version. Preserve the activity history separately.

## Applying the ideas to case management

Try one role at a time. For a submitter, begin with a direct route to create and a small list of their cases. For a reviewer, open on assigned decisions. For a manager, put exceptions above the work queue and move deep analysis into a separate view. Use a common record page across all three. Select the available actions from the current stage and the caller’s rights.

Start with a functional native form. Check headings, reading order, visible field labels, group boundaries, file readiness and the primary action in the default theme. Then experiment with a profile for spacing, responsive navigation, a side preview, badges and chart alignment. Avoid adding controls to compensate for weak grouping. Preserve a usable route with enhancement scripts unavailable.

## Visual comparison protocol

Choose one entry in patterns.json. Compare matching viewport, role and record state. Use the question and review fields as prompts for a human or a model. Record the precise location of each finding and one proposed correction. Do not score pixel similarity.

| Check | Evidence to look for |
|---|---|
| Orientation | A clear page purpose, scope and identity without unnecessary repetition |
| Priority | The user’s most important next action or deadline is easy to locate |
| Density | Labels, values and controls are distinguishable. No redundant widgets or empty panels |
| Context | Record, stage, owner and relevant evidence remain understandable |
| Narrow layout | No horizontal page scroll, clipped labels or premature action row |
| Clarity | State uses words as well as color. Consequences and recovery are clear |

Use 0 for a visible failure, 1 for partial success and 2 for clear success. Mark missing evidence unknown. Report coverage alongside any score. Exclude inapplicable checks with a reason. Keep the visual assessment separate from functional grading.

Test separately in Runtime with empty, populated, closed, unauthorized and slow-loading states. Check keyboard navigation, focus restoration, rejected writes, file transfer completion, concurrent changes and server-side permission checks. Static pictures prove none of these.

## Files

Open index.html locally. The six HTML concepts are rendered from concepts.html. Each has desktop and phone PNGs. The phone versions are original adaptations. The controls in the pictures are illustrative. Implementation links refer to separate, reusable project examples.
