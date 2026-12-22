---
name: k2-dotnet-service-brokers
description: Build and deploy classic K2 ServiceSDK .NET brokers for native integrations, dynamic schemas and specialized authentication.
---

# .NET ServiceSDK

[Look up k2broker fields](../k2-builder/references/manifest-lookup.md)


Use the validated builder environment and project feedback process. Prefer built-in brokers for supported connectors and JSSP for simple HTTP transformations. Copy [advanced-provider](assets/examples/advanced-provider) into the project. Read [SDK contract](references/sdk-contract.md) before changing schema.

Derive the entry point from ServiceAssemblyBase. Prefer static attributes unless configuration requires dynamic DescribeSchema. Validate object, method and input. Set ServicePackage.IsSuccessful and sanitize ServiceMessages on failure. Treat the DLL as trusted server code. Allowlist paths and destinations, bound time, rows and sizes, and never accept arbitrary commands, assemblies or types. Use least privilege and protected credentials.

Unit-test outside K2. Run `scripts/build-broker.ps1 -ExampleRoot DIR -Clean` against installed ServiceSDK. Never redistribute K2 binaries or restart services from build events. Check dependency licenses and assembly conflicts.

Use `k2env.ps1 invoke --name ENV --command powershell -NoProfile -File ABSOLUTE_PATH_TO_k2broker.ps1 COMMAND -Manifest FILE`. Run doctor and plan first. Deployment copies the owned DLL to K2\ServiceBroker, restarts K2 Server, registers the fixed Service Type, creates or refreshes the instance and generates SmartObjects. Confirm restart scope and identical release binaries on every farm node before `deploy -Confirm`.

Verify GUIDs, DLL hash and live methods. Refresh all affected instances and regenerate SmartObjects after schema changes. Report test results, downtime and rollback. Restrict authorized cleanup to exact owned names, GUIDs and assembly filename in dependency order. Never replace product binaries or edit K2 databases.
