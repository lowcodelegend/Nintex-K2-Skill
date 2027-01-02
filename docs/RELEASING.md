# Packaging and installing K2 skills

Source builds require the .NET Framework 4.8 Developer Pack so MSBuild resolves reference assemblies instead of falling back to the GAC. The operational packages require only the .NET Framework 4.8 runtime already required by the supported K2 Five installation.

## Release configuration

Maintain suite and skill versions in `release/skills.json`. Each skill entry declares:

- The skill name, semantic version, and target platform.
- An optional build script and named PowerShell parameters.
- Build outputs to add after the entire development `tool` tree is excluded.
- An optional executable version check that prevents release metadata and tool versions from drifting.

Release archives are operational packages, not development checkouts. They include the declared compiled executables/configuration, runtime wrappers, capability references, and examples. They exclude .NET source, project/solution/resource files, and `scripts/build.ps1`. Source and build support remain in the Git repository for explicit tool development.

Each packaged skill includes `LICENSE` and `LICENSING.txt`, which identifies GPL-3.0-only and links to the corresponding source archive at the build's exact Git commit. Preserve these files when redistributing packages and provide the actual corresponding source for any modifications you distribute.

Shipped PowerShell is limited to runtime entry points: specialist/`k2env` wrappers provide stable invocation and exit-code propagation, `k2build.ps1` is the solution orchestrator, and `copy-example.ps1` validates bundled references while copying fixtures. Runtime wrappers must fail with a reinstall message when their executable is missing; do not ship rebuild switches or source-checkout fallback logic.

Do not declare or package K2's `SourceCode.*.dll` assemblies. The CLIs resolve those proprietary assemblies from the target K2 installation.

## Update manifest schemas

For PowerShell readers, `# @schema-read` maps variable names to manifest paths. For example, `{"members":{"bundle":"","q":"queries"}}` checks `$bundle.code` and `$q.where` against root and Query fields. Use `get` for literal keys passed to `Get-PropertyValue` or `Get-OptionalValue`. The parser inspects PowerShell syntax without running the reader. New fields or stale mappings fail the build. Map new aliases deliberately and review dynamic keys and conditional rules by hand.

The six .NET tools expose public inputs through their compiled manifest classes. `build/read-cli-models.ps1` reads JSON aliases, properties, lists, dictionaries, nullable types and field constraints. Use `ManifestField` on the model for required inputs, bounds and help. Reuse the validator’s constants for finite choices. For a portable whole-string pattern use the same constant in `PatternBody` and the CLI. For each value of a string map use `ValuePatternBody`, as on `BoxStep.inputs`. The exporter and runtime add their respective anchors. For PowerShell readers the generator infers shapes from shipped examples and merges the `# @schema` declarations beside the reader. Bind a limit or choice list to the variable the validator uses, for example `"maxItems":{"$ps":"maxQueries"}`. The exporter reads one integer or double-quoted string-array assignment without executing the reader. Update the remaining declarations when the reader changes. Arbitrary script validation and cross-file rules still require the specialist CLI.

```powershell
python -B build/generate-cli-schemas.py --build --write --skill k2-smartforms
python -B build/generate-cli-schemas.py --check
python -B build/test-manifest-generation.py
python -B build/test-manifest-lookup.py
./build/test-cli-schemas.ps1
```

Omit `--skill` to rebuild every reflected CLI. The offline tests use PowerShell 7.5. Package creation checks the selected contracts after compilation and fails on drift. `-SkipBuild` checks the existing binaries. The generator also builds the shared `k2-builder/assets/schemas/catalog.json` from release command names and PowerShell declarations. Every package checks that inventory, even for a single skill. Include the updated Builder when adding or moving a CLI. Commit changed schemas and the catalog with their inputs. Run `python build/measure-skills.py --check` to see core, optional references and schemas separately.

## Build packages

Commit all release changes, then run:

```powershell
& '.\build\package-skills.ps1'
```

The packager refuses a dirty Git worktree by default. Use `-AllowDirty` only while developing the release scripts. Use `-Force` to replace an existing output directory for the same suite version.

Package selected skills with:

```powershell
& '.\build\package-skills.ps1' -SkillName 'k2-sql-smartobjects'
```

Outputs are written under `dist/<suite-version>/`:

```text
k2-sql-smartobjects-0.1.0-win-x64.zip
k2-sql-smartobjects-0.1.0-win-x64.zip.sha256
k2-skills-0.1.0-win-x64.zip
k2-skills-0.1.0-win-x64.zip.sha256
release.json
SHA256SUMS
```

The packager validates skill metadata, builds declared tools, verifies tool versions, rejects source and other forbidden files, creates sorted ZIP entries with fixed timestamps, and writes SHA-256 checksums. The suite archive contains all selected skills; with one selected skill it is intentionally content-identical to that skill archive.

## NVIDIA checks

Packaging runs [NVIDIA SkillEvaluator](https://docs.nvidia.com/skills/skillevaluator/) 1.5.0 on the exact files people install. Install it once with `python -m pip install skillevaluator==1.5.0`, and Gitleaks with `winget install --exact --id Gitleaks.Gitleaks`. The first run downloads its security scanner. No skill text is sent to a language model.

It checks structure, versions, personal data, secrets, licences, dependencies, hidden characters, security and quality. A new serious finding or a quality score below 80 stops the package. Findings that someone has read and accepted are in `build/nvidia-reviewed.json`, each with a reason. Add an entry only after reading the flagged file. Compiled tools are accepted only if `release/skills.json` lists them.

NVIDIA's default policy refuses copyleft licences. `build/nvidia-policy.yaml` lifts that rule, but the policy can't name one licence. `evaluate-skills.py` therefore checks that the licence is GPL-3.0. A fork with another licence changes `licence` in `build/nvidia-reviewed.json`.

Gitleaks also scans every commit. `.gitleaks.toml` allows one value, K2's fixed ID for the Folio field. If a real secret is found, revoke it first. Deleting the file leaves it in the history.

Without SkillEvaluator or Gitleaks, packaging warns and `release.json` says `not run`. Use `-RequireEvaluation` for every release. To check any folder of skills:

```powershell
python build/evaluate-skills.py ./skills
```

Run this from a clean checkout. Compiler leftovers in `obj` folders contain local paths and are reported, but they are never packaged.

## Bloat and content audit

Before committing a release, inspect both repository additions and packaged payloads:

```powershell
git status --short
git ls-files --others --exclude-standard |
  ForEach-Object { Get-Item -LiteralPath $_ } |
  Sort-Object Length -Descending |
  Select-Object -First 40 Length, FullName

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead('.\dist\<version>\k2-skills-<version>-win-x64.zip')
try {
  $zip.Entries | Sort-Object Length -Descending |
    Select-Object -First 40 FullName, Length, CompressedLength
} finally {
  $zip.Dispose()
}
```

Keep only durable source, reusable fixtures, and curated final validation evidence. Send raw screenshots, video frames, disposable browser profiles, temporary packages, and intermediate render passes to ignored `.artifacts` or `.tmp` directories. Repository-level solution examples and spike evidence do not belong in the operational suite ZIP.

The packager must continue to reject `.cs`, project/solution files, debug symbols, local/secrets files, build scripts, and proprietary `SourceCode.*.dll` assemblies. Do not weaken those exclusions to make a package pass.

## Install packages

Install a single-skill or suite archive with:

```powershell
& '.\build\install-skills.ps1' `
    -PackagePath '.\dist\0.1.0\k2-skills-0.1.0-win-x64.zip'
```

The default installation directory is `$CODEX_HOME/skills`, or `$USERPROFILE/.codex/skills` when `CODEX_HOME` is unset. Override it with `-InstallRoot`.

The installer requires the adjacent `.sha256` file unless `-ExpectedSha256` is provided. `-SkipChecksum` is an explicit escape hatch for locally produced packages and should not be used for distributed releases.

Existing skills are never replaced implicitly. Replace them with:

```powershell
& '.\build\install-skills.ps1' `
    -PackagePath '<package.zip>' `
    -Force
```

The previous installation moves to a timestamped backup before the new directory is moved into place. Backups default to a sibling of the installation root named `<install-root>.backups`, keeping old `SKILL.md` files outside the active skills tree. Override this with `-BackupRoot`.

After installation, compare the configured skill names with the directories in the target root and run every declared `versionCommand`. A successful archive build does not prove that the active agent installation was updated. Restart or reload the agent session after replacement.

## Roll back

Restore the newest backup with:

```powershell
& '.\build\install-skills.ps1' `
    -RollbackSkill 'k2-sql-smartobjects'
```

Use `-BackupId '<directory-name>'` to select a specific backup. Rollback preserves the replaced current installation as a new `pre-rollback-*` backup, allowing the rollback itself to be reversed.

## Release checklist

1. Update versions in `release/skills.json` and any declared tool version output.
2. Build and test each changed skill against disposable artifacts.
3. Commit the release changes.
4. Run the packager with `-RequireEvaluation` and without `-AllowDirty`.
5. Require `release.json` to contain `"dirty": false`; an `-AllowDirty` package is a development artifact and must not be published.
6. Inspect `release.json` and verify `SHA256SUMS` independently.
7. Confirm the ZIP contains every configured skill and no `.cs`, `.csproj`, `.sln`, `.resx`, `scripts/build.ps1`, secret/local files, debug output, or proprietary K2 assemblies.
8. Review the largest repository additions and ZIP entries for raw capture frames, duplicate evidence, or intermediate packages.
9. Install the suite ZIP into a disposable root and run each packaged tool's version/doctor command.
10. Install the verified suite into the intended active skill root, confirm every configured skill directory exists, and reload skill discovery.
11. Publish the per-skill and suite ZIPs, checksum sidecars, `release.json`, and `SHA256SUMS` together. Never publish a ZIP without its matching metadata.
