# Document repository and host

When documents are relevant, ask one combined question where possible. Offer K2 storage, SharePoint library with standalone K2, SharePoint library with embedded Forms, another repository with standalone K2, or another repository with embedded Forms. Allow an independent host. Capture documents (none, k2, sharepoint, custom) and uiHost (k2, sharepoint, custom) independently of record storage. E.g. SmartBox claims + SharePoint receipts + SharePoint intranet. Reuse specified choices. Do not add uploads to unrelated apps.

## Contracts

- K2 files. For SmartBox use File. With SQL records and K2 document storage create a linked SmartBox document object separately. Choose inline versus list and upload subview per app. Review size, retention, file types, scanning requirements and record visibility.
- SharePoint backend. Discover the existing K2 integration and library SmartObject. Prefer its out-of-box operations. Inspect actual method names and property types on target. Never assume a document service category proves site configuration. Confirm library, folders, content types, required metadata, versioning and authentication. See [Nintex upload example](https://help.nintex.com/en-us/nintexautomation/userguide/5.7/content/How-Tos/AttachmentControl/AttachmentUploadToLibrary.htm) and [SharePoint reuse](https://help.nintex.com/en-US/nintexautomation/userguide/5.10/Content/Create/K2ForSharePoint/Create/ReusingK2forSharePointArtifacts.htm).
- Other backend. Prefer an existing supported connector or SmartObject. Map operations explicitly. Escalate to a custom broker only for missing capabilities. Keep credentials in the environment.
- For external documents set applicationDesign.documentBinding with repository, connector (SmartObject system name), identity (execution mode), upload, download, metadata, stableId, fileInput and fileOutput. Run scripts/Test-K2DocumentBinding.ps1 SOLUTION DATA_MANIFEST through k2env invoke for single-object metadata checks. Multi-object integrations require explicit per-method review.
- Store the parent key, provider/repository, immutable item ID, name, version token, optional canonical link, operation ID and status. Avoid duplicate file bytes, temporary signed URLs and browser-submitted owner authority. Require authorization for both parent and document. Verify direct links and connector/service-account access separately.
- Authorize the saved parent. Reserve a pending operation, upload, capture item ID, verify metadata then mark linked. On timeout reconcile by operation ID before retry. Test duplicate filenames, replacement, rename, orphan recovery and retention. A cross-system upload cannot rely on a single database transaction. Never delete a remote file automatically on a failed link.

## Host and acceptance

For embedded Forms set hostUrl to an HTTPS landing page. Verify supported embedding and SSO, frame policies, cookies, MFA redirects, navigation, sizing, keyboard use, deep-linked tasks and access denial. Do not weaken browser protections. Suppress duplicate project navigation with noHeaderReason only when the host supplies it. Keep standalone links working.

When authorised to simulate a repository, run scripts/test-document-integration.ps1. It models separate reference and byte stores, operation replay, version conflicts, record and repository denial and host allowlisting. It does not call SharePoint, inspect live ACLs or establish iframe compatibility.

Test upload, list, open, version, allowed removal, denied foreign record and direct file access, including after revocation. P&D analysis must list connector and library remapping, host pages, site permissions, configuration and environment-bound identifiers. Do not package operational documents by default.
