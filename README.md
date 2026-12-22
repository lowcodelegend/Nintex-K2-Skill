# Nintex K2 Skills

Turn a business request into an editable K2 Five application. Ten agent skills and their command-line tools build SmartObjects, Views, Forms and workflows. Start with a data model or a complete app.

**Use a dedicated Windows x64 developer VM with self-hosted K2 Five.** Promote apps to other environments with K2 Package and Deployment (P&D).

## Quick start

After [installation](#install), try this in a fresh coding agent session.

> Use k2-builder to make an expense claim app. Staff enter itemised claims and attach receipts. Managers can approve, reject or return a claim for correction. Send approved claims of AED 500 or more to Finance. Show staff their own totals and outstanding tasks. Show me the plan before deploying.

The agent clarifies storage and permissions, verifies native K2 first, then adds optional styling and controls. [More examples](docs/qualification-prompts.md)

## Features and patterns

| Area | What you can build |
|---|---|
| Applications | Shared registers, service desks, quotations, expense approvals and [investigations with editable stages](skills/k2-builder/references/stage-composition.md) |
| Data | [SmartBox and native Queries](skills/k2-smartbox-smartobjects/references/project-queries.md), [SQL transactions](skills/k2-sql-smartobjects/references/sql-design.md), parent and child records, lookups and conflict checks |
| [Design gallery](skills/k2-builder/references/gallery.md) | Six desktop and phone layouts, [About guides](skills/k2-builder/references/about.md), [role-controlled Settings](skills/k2-builder/references/application-pages.md), Superuser previews and English/Arabic demo captions with right-to-left layout |
| SmartForms | [Master-detail](skills/k2-smartforms/references/master-detail.md), conditional rules, shared headers, responsive lists, [native translation guidance](skills/k2-smartforms/references/localization.md), deferred tabs, [inline, expanding and dialog editors](skills/k2-smartforms/references/list-experience.md) |
| Dashboards | Native charts with [click and keyboard filters](skills/k2-smartforms/references/dashboard-design.md), KPIs, worklists, saved searches and paging |
| Security | [K2 roles](skills/k2-builder/references/native-access.md), Form and navigation access, trusted caller identity and separate record permissions |
| Workflows | [SmartBox workflows](skills/k2-workflows/references/smartbox-flow.md), start and task Forms, [approval matrices](skills/k2-workflows/references/approval-matrices.md), corrections, parallel case work, delegation, deadlines, escalation and reopening |
| Documents and integration | Versioned files, comments, [hybrid document storage](skills/k2-builder/references/documents-and-hosts.md), REST, JavaScript and .NET brokers |
| Presentation | K2 Modern, [packaged Style Profile CSS and JavaScript](skills/k2-style-profiles/references/packaged-assets.md), Web Components and accessible Gantt charts |
| Verification | Two-user Runtime journeys, denied actions, Designer checks, stored-state comparison and [package analysis](skills/k2-package-deployment/SKILL.md) |

See the [pattern and CLI guide](docs/features.md) and [tested scope and limitations](docs/phase-status.md).

## Build

From a clean checkout on the K2 VM, use PowerShell 7.2+, Windows PowerShell 5.1, .NET Framework 4.8 Developer Pack, Python 3.11+, Node.js 22+, npm and Edge. [Setup details](docs/setup.md)

Use PowerShell 7.5 for [manifest lookup](skills/k2-builder/references/manifest-lookup.md) and the benchmark. [Refresh schemas after changing a CLI](docs/RELEASING.md#update-manifest-schemas).

```powershell
npm install --prefix "$HOME/.cache/k2-runtime" playwright-core axe-core
./build/package-skills.ps1
```

## Install

```powershell
$v = (Get-Content ./release/skills.json -Raw | ConvertFrom-Json).suiteVersion
./build/install-skills.ps1 -PackagePath "./dist/$v/k2-skills-$v-win-x64.zip"
```

The installer checks the ZIP checksum. Use `-Force` to back up and replace installed skills. Codex is the default. For Claude Code add `-InstallRoot "$HOME/.claude/skills"`. [Discover and validate the local environment](docs/setup.md#first-connection), then restart the agent.

## Model compatibility

The [expense claims benchmark](benchmark/README.md) compares Codex and OpenCode with LM Studio. Agents build the actual K2 project and can correct CLI errors. Half the score comes from the authored project and half from a live two-user test. Reports show failures, evidence, time, retries and tokens by task. Other agents can use the file handoff. Model results will follow a stable release.

## Supportability

Under the maintainer’s agreement with Nintex Support, K2 supports the generated application artifacts when the tools run on individual developer VMs and the artifacts are deployed through P&D. Check your own support terms for custom code and external dependencies. [Nintex P&D considerations](https://help.nintex.com/en-US/nintexautomation/userguide/current/Content/PackageAndDeploy/PandD-Considerations.htm)

[GPL-3.0-only](LICENSE) · [Release guide](docs/RELEASING.md) · [Contributing and feedback](skills/k2-builder/references/skill-feedback.md)
