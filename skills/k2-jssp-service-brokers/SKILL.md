---
name: k2-jssp-service-brokers
description: "Use when connecting K2 to an HTTP API with a JavaScript Service Provider broker that turns JSON into SmartObjects. Not for .NET libraries (k2-dotnet-service-brokers)."
---

# JavaScript Service Provider

[Look up k2jssp fields](../k2-builder/references/manifest-lookup.md)


Use the REST broker if its native schema already works. Choose .NET for filesystem, native SDKs, dynamic schemas or custom authentication. Follow builder environment and project feedback instructions. Copy [rest-shaping](assets/examples/rest-shaping) to the project. Read [runtime contract](references/runtime-contract.md) before implementation.

Keep metadata, ondescribe and onexecute explicit. Define a small flat schema. Reject unsupported objects and methods. Validate inputs, encode path and query values, allowlist origins and cap response sizes, rows and time. Keep secrets out of scripts and logs. Test asynchronous XHR success, empty and error paths with mocks.

Build one .jssp with `scripts/build-broker.ps1 -ExampleRoot DIR`. Run `k2env.ps1 invoke --name ENV --command powershell -NoProfile -File ABSOLUTE_PATH_TO_k2jssp.ps1 COMMAND -Manifest FILE`. Check doctor and plan for exact unique names before authorized `deploy -Confirm`.

Verify Service Type and Instance GUIDs and generated SmartObject methods. Smoke-test parameterless Lists. On schema changes update the existing script, refresh the instance and regenerate SmartObjects. Avoid duplicate registrations. Report script hash, deployed objects, response checks and limitations.

Authorized `cleanup -Confirm` deletes generated SmartObjects, instance, script and Service Type. Confirm exact ownership first. Leave K2 databases, product configuration and JavaScript host binaries untouched.
