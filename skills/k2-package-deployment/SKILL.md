---
name: k2-package-deployment
description: Plan and execute self-hosted K2 Package and Deployment promotions, dependency analysis, target resolution and explicit SmartBox Package Data decisions.
---

# K2 Package and Deployment

[Look up k2package fields](../k2-builder/references/manifest-lookup.md)

Review [application dependencies](../k2-builder/references/composition.md), Query sources, [library and host mappings](../k2-builder/references/documents-and-hosts.md), target grants and assets separately from native package contents.


Use the project feedback process and validated source and target profiles. Match K2 release, fix pack/CU and .NET versions. For SharePoint artifacts use the K2 Package and Deployment UI. Prepare a recovery package or source manifests. Rollback is not automatic.

For a new server or an installer first read [what a package leaves for the target](references/target-setup.md).

Start from [template](assets/package-manifest.template.json). Read [manifest](references/manifest.md), [policy](references/package-policy.md) and [PowerShell flags](references/powershell.md). Use `scripts/k2package.ps1 COMMAND -Manifest FILE`. Keep credentials external.

1. Run doctor and plan. Present every included definition, dependency, exclusion, reference, dataset and external prerequisite. Validate provider and classification separately. Include unplaced profile controls explicitly. Check K2 5.9+ Web Component definitions and resources in the archive. Broker installation, SQL data, hosted assets, configuration, role members, permissions and translations require separate handling. Find source addresses and accounts with `scripts/inspect_package_bindings.py`.
2. For [SmartBox data](references/smartbox-data.md), confirm storage from live definitions and Service Instance. Recommend explicitly classified native reference datasets. Exclude transactional, environment-specific and unknown data by default. Package Data includes the whole dataset. Use separate loaders for merges or row selection. Never package SQL, external or composite data this way.
3. Obtain approval for the complete package plan before `package -Confirm`. Compare native inventory with reviewed definitions and datasets. Preserve XML, KSPX, log and SHA-256. Report native size warnings.
4. Run plan-deploy with analysis. Show Default, Deploy, Exclude and UseExisting decisions, overwrites and each target data choice. Resolve conflicts and obtain deployment approval separately. Use `deploy -Confirm` with reviewed flags. Stop on partial failures and verify ordinary target entry points and data.

For local Form analysis run `scripts/Compare-K2FormPlan.ps1 -Manifest FORM_JSON -Plan SAVED_PLAN_LOG` after plan. Review external dependencies separately. A plan cannot prove promotion or rollback.
