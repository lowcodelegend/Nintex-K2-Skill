# K2 Skills 1.19.5

The first published release since 0.88.1. It contains all ten skills for Windows x64. [Quick start](https://github.com/lowcodelegend/Nintex-K2-Skill#quick-start)

## What's new since 0.88.1

- **One route for a new app.** Plan, build, then compare with the plan. The assistant writes a few short design files, and one script, `k2app.ps1`, checks, deploys and removes the app.
- **Less to read.** In our test builds, models opened about three quarters less guide text than with 1.18.11.
- **More mistakes caught before they reach K2**, such as wrong field names, missing keys, empty pages, query names that K2 refuses, and workflow steps that use an old value.
- **Workflows keep their start rights** when they are replaced.
- **Every package is checked** with NVIDIA SkillEvaluator and Gitleaks.
- **A new README** with sample prompts, advice on sensitive work and digital sovereignty, and a guide to making your own fork.

## Benchmark

On 1.19.4, three local models each built the same test app three times. All nine apps passed all 14 checks. [Every result and its limits](https://github.com/lowcodelegend/Nintex-K2-Skill/blob/master/benchmark/results.md)

## Changes since 1.19.4

These follow from a review of the security findings. The benchmark was not repeated, because the steps for building an app are the same.

- The two bundled CSS packages are now readable source files instead of archives.
- The JavaScript syntax check passes no environment data.
- The example .NET broker ships as source only. Build it with `scripts/build-broker.ps1`.
- Some wording that the scanner misread is clearer.

## Upgrade

`install-skills.ps1 -Force` backs up your installed skills, then replaces them. Restart your assistant afterwards. Apps that you already deployed are not changed.

If you come from 0.88.1, read the [quick start](https://github.com/lowcodelegend/Nintex-K2-Skill#quick-start) again. The way to build a new app is different.

Check the download against its `.sha256` file. The installer does this for you.
