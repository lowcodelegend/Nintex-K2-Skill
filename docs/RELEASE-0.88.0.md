# K2 Skills 0.88.0

This Windows x64 bundle includes all ten skills on the current main development branch.

## Changes

- SmartForms 0.55.0 adds manual List searches. Declare listSearch.inputs and buttonText on a list view. The CLI checks input properties and method parameters, places controls in the toolbar and binds the existing grid results to the button. Parameterless lists still load automatically.
- SmartForms now rejects explicit List selections on capture views. Use a list view for collections and capture for a single-record Read.
- Fixed the forms-only replacement retry. The second process receives only the resume flag. Web Components now reports the package version 0.4.3.
- Includes upstream SmartBox decimal support, label wrapping, Form reference handling, Builder checks, console authentication improvements and Package and Deployment inventory fixes.

## Upgrade notes

The bundled workflow tool remains at 0.19.0-spike.4. Workflow authoring now uses a configured Workflow Import Service to create Designer drafts. Complete integration and publishing in Designer. Review the workflow importer instructions before upgrading any automation.

Upstream removed the case management skill from this suite. The installer only updates included skills. Keep a backup of existing installations.

## Verification

The native department search passed K2 Designer hydration and an operator-confirmed Runtime test. Required property and method-parameter mappings have synthetic regression coverage. The external SearchShows and ListCast service was unavailable for an exact integration test.
