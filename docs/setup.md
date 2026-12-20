# Set up a K2 developer VM

Use a dedicated Windows x64 VM with self-hosted K2 Five, Windows PowerShell 5.1, .NET Framework 4.8 and management rights. Run the coding agent and the installed skills on that machine. SQL-backed apps also need SQL Server access. Protected workflow trials require an authorized local database creator and the [workflow importer](../skills/k2-workflows/references/workflow-importer.md).

## Build and install

Use PowerShell 7.2+, Python 3.11+ on PATH as `python.exe`, Node.js 22+, npm, Microsoft Edge and the .NET Framework 4.8 Developer Pack. The full build includes control isolation and browser tests. Install the reference assemblies if missing.

```powershell
Test-Path 'C:\Program Files (x86)\Reference Assemblies\Microsoft\Framework\.NETFramework\v4.8'
# If missing
winget install --exact --id Microsoft.DotNet.Framework.DeveloperPack_4 --version 4.8
```

From a clean checkout of the desired revision, run the [Build and Install commands](../README.md#build). To use a separate browser dependency location set `NODE_PATH` to its `node_modules` directory. For a trusted prebuilt installation, put the suite ZIP beside its matching `.sha256` file and pass the path to `build/install-skills.ps1 -PackagePath`. The K2 assemblies remain on the VM. See [release and rollback](RELEASING.md).

## First connection

Choose the skill root. For a custom `CODEX_HOME` use its `skills` directory.

```powershell
$skillsRoot = Join-Path $HOME '.codex\skills'
# For Claude Code use the directory below instead
# $skillsRoot = Join-Path $HOME '.claude\skills'
$builder = Join-Path $skillsRoot 'k2-builder'
& "$builder\scripts\Get-K2ApplicationBuild.ps1" -RequireRelease
& "$builder\scripts\k2env.ps1" list
```

Reuse an existing profile whenever possible. For a new installation, discover it once. The commands below choose the new profile as the default.

```powershell
& "$builder\scripts\k2env.ps1" discover --name k2-local --default
& "$builder\scripts\k2env.ps1" validate --name k2-local
& "$builder\scripts\k2env.ps1" show --summary --output json
```

[Environment discovery](../skills/k2-builder/references/environment-profiles.md) identifies K2 endpoints, security labels, Style Profiles and shared Views. For a non-integrated deployment identity use the onboarding prompt. Keep credentials out of prompts, JSON, shell history and Git. SQL access, deployment identity and Runtime sign-in are separate.

Restart the coding agent in a new project directory. Use the [quick start](../README.md#quick-start). For attended OIDC or MFA use [dedicated Edge sessions](../skills/k2-smartforms/references/saved-sign-in.md). Keep the two test identities separate. Validate both before any application test writes.

## Work from an example

Copy a bundled example to a new folder outside the repository. Read the manifest and plan before authorizing any changes.

```powershell
& "$builder\scripts\copy-example.ps1" -Name corporate-workflow -Destination "$HOME\my-k2-solution"
Set-Location "$HOME\my-k2-solution"
& "$builder\scripts\k2build.ps1" validate -Manifest '.\solution-manifest.json'
& "$builder\scripts\k2build.ps1" plan -Manifest '.\solution-manifest.json'
```

Use [application operations](../skills/k2-builder/references/application-operations.md) to inspect interrupted actions and resolve partial writes. Keep the [project learning log](../skills/k2-builder/references/skill-feedback.md) and approved manual customizations with the source. For a full generated project see [solution manifests](../skills/k2-builder/references/solution-manifest.md) and [deployment handoff](../skills/k2-builder/references/deployment-handoff.md).

## Measure context

From the repository root, run `python -m pip install tiktoken` for these optional measurements. A SKILL.md is the entry document. Load references as needed. The estimates cover file content and exclude conversations, discovery and tool responses. The [application benchmark](../benchmark/README.md#time-retries-and-tokens) records actual usage when the provider supplies it.

```powershell
python build/measure-skills.py --check --trials
python build/measure-skills.py --root "$HOME/.codex/skills" --include k2-builder --include k2-smartforms --include k2-smartforms/references/list-experience.md --json "$HOME/k2-size.json"
```

## Licence and contributions

The original tools, skills, documentation and examples are licensed under the [GNU GPL version 3 only](../LICENSE), unless a file states otherwise. Third-party materials retain their respective licences. Please share reusable fixes and learnings through issues or pull requests. See [release instructions](RELEASING.md) for redistributing source and packaged binaries.
