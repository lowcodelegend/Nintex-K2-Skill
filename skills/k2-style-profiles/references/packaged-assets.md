# Carry Style Profile files in a K2 package

Use this option on compatible self-hosted K2 5.9+ targets when recipients should import one KSPX and select a Style Profile without configuring a separate file host. The modern Web Component holds the files. The **Style Profile** loads them. Leave the control off every Form and View.

This uses an internal K2 resource handler. The files were readable without sign-in on the tested server. Use only browser-safe content. If the files must require authentication, verify target access controls first or use a suitable authenticated host.

## Prepare the carrier

1. In the source environment, use the Web Components skill to build and register a modern control with a unique tag. Bundle dependencies locally. For this example the tag is `pfa-assets`, and the manifest declares `pfa-assets-runtime.css` in `runtimeStyleFileNames` and `pfa-assets-runtime.js` in `runtimeScriptFileNames`.
2. Give Designer a static preview such as “Do not place this control on a Form or View. It stores CSS and JavaScript for PFA.Sample Style. Apply the Style Profile to your Form instead.” An accidental placement should remain hidden at Runtime. Keep registration idempotent.
3. Run the enhancement from the profile script without waiting for a control instance or its `connectedCallback`. Return early in Designer, wait for the native Form, and avoid duplicate changes. Scope CSS to owned elements in Runtime. Test Designer pages with no control present too.

The normal control validator expects tag-scoped CSS and the browser fixture expects a visible child. A carrier with page CSS and an empty Runtime host needs specific checks. The trial used a project-local validator allowing only `html:not(.designer) .runtime-content .form > p.pfa-note` for that carrier's Runtime CSS, and asserted an empty hidden host. Keep ordinary control checks intact. Do not add a dummy control to satisfy validation.

## Link files by name

Use the [manifest](manifest.md) with these fields, retaining the project identity, K2 connection and category. Replace the sample tag and filenames with the exact registered values. The first `/Runtime` is the application path on this server. Confirm the full handler path in browser network traffic on each target.

```json
{
  "styleProfile": {
    "files": [
      {
        "type": "css",
        "url": "/Runtime/Runtime/AnonymousResources.ashx?method=GETCUSTOMCONTROLSTYLEFILE&controlName=pfa-assets&fileName=pfa-assets-runtime.css"
      },
      {
        "type": "js",
        "url": "/Runtime/Runtime/AnonymousResources.ashx?method=GETCUSTOMCONTROLSCRIPTFILE&controlName=pfa-assets&fileName=pfa-assets-runtime.js"
      }
    ]
  },
  "hosting": { "enabled": false, "configureIis": false },
  "verification": { "requireDesignerIsolation": true, "verifyHttp": false }
}
```

Use [k2style](cli.md) to plan, deploy and inspect the checked-in profile through FormsManager. Supply raw relative URLs and explicit types. Designer can reject the `.ashx` extension even when the response is valid. Check the stored links again after Designer edits. No IIS mapping or file copy is needed.

Use `fileName` instead of `fileHash`. Omitting both returned HTTP 200 with a two-byte payload. For updates, version the filenames and change the manifest and profile links together. URL-only verification checks metadata. Check the actual responses separately over HTTPS.

## Include the control explicitly

A URL string does not establish a placement dependency. Select the registered control and profile in Package and Deployment along with any sample Form, View and data definitions. If generating native package XML, include these entries inside `incs` alongside the application items.

```xml
<incs>
  <i n="pfa-assets" ns="urn:SourceCode/SmartForms/Control" includeDependencies="true" />
  <i n="PFA.Sample Style" ns="urn:SourceCode/SmartForms/StyleProfile" includeDependencies="true" />
</incs>
```

Check the generated XML before packaging. Some package helper versions omit unplaced controls or cannot emit the StyleProfile namespace. Use native P&D or a reviewed project-local config in that case. Inspect the KSPX for the actual control ZIP and matching resources, then check the deployment plan for both definitions. Resolve tag collisions before import. Check linked profiles before retiring a carrier, even if K2 reports zero placements.

## Prove it works

- On a signed-in modern Form with the profile applied, confirm `document.querySelectorAll("pfa-assets").length === 0`. Check both filename requests, final status, MIME types and content against the packaged files. Confirm one visible JavaScript change and its computed CSS. Compare a Form without the profile.
- Repeat after importing into a clean compatible environment. Verify the target path, CSP, caching and Designer isolation. Avoid claiming portability until this passes.

On build 5.1021.26324.1, a native Form with zero instances displayed one paragraph inserted by JavaScript and styled green by CSS. Both requests returned 200 and the archive contained the exact control ZIP. A second-server import was not tested.
