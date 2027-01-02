# Nintex K2 Skills

Describe the app you need. Your AI coding assistant builds it in self-hosted K2 Five, with real SmartObjects, forms, workflows and styling that you can open and edit in K2 Designer.

Works with Claude Code, Codex and OpenCode, using a cloud model or one on your own hardware.

## Quick start

You need a **Windows x64 developer VM with K2 Five**, not a production server.

**1. Install.** You need Git, Python 3.11+ and Node.js 22+. Run this in PowerShell 7:

```powershell
git clone https://github.com/lowcodelegend/Nintex-K2-Skill.git
cd Nintex-K2-Skill
$v = (Get-Content ./release/skills.json -Raw | ConvertFrom-Json).suiteVersion
$zip = "k2-skills-$v-win-x64.zip"
foreach ($f in $zip, "$zip.sha256") {
    Invoke-WebRequest "https://github.com/lowcodelegend/Nintex-K2-Skill/releases/download/v$v/$f" -OutFile "../$f"
}
./build/install-skills.ps1 -PackagePath "../$zip" -InstallRoot "$HOME/.claude/skills"
```

Claude Code and OpenCode both read that folder. For Codex, leave out `-InstallRoot`. To build the package yourself, see [Build](#build).

**2. Connect.** Restart your assistant in a new, empty folder and say:

> Use k2-builder to find my local K2 server and save it as the default environment. Don't change anything in K2.

**3. Build.**

> Use k2-builder to make an equipment loan app. Staff request one or more items for a date range. Their manager approves or declines. Show staff their own loans. Show me the plan before you deploy.

Answer its questions, check the plan, and let it deploy. Then open the app and ask for changes in plain words.

## Things you can do

You can start anywhere. Each prompt works on its own.

| You want to | Try saying |
|---|---|
| Build a whole app | "Build an expense claim app with receipts. Claims over 500 also go to Finance." |
| Change an app | "Add a cost centre to the loan app. Show it on the request, the approval page and the list." |
| Find out what's wrong | "Approved requests still show as waiting. Find out why, and show me the fix before you apply it." |
| Design data in K2 | "Model suppliers, contracts and renewal dates in SmartBox, with sample data. No forms yet." |
| Use SQL Server | "Create SQL tables for orders and order lines, and SmartObjects for both. Stop two people overwriting each other." |
| Improve a form | "Turn this long form into tabs, and let people add order lines without leaving the page." |
| See what's going on | "Add a dashboard of open cases by status. Clicking a bar should filter the list." |
| Automate approvals | "Add a second approver above 10,000, a reminder after two days, and a way to send a request back." |
| Match your brand | "Make a Style Profile from our brand colours, with a sidebar, and apply it to the loan app." |
| Add a custom control | "Make a control that shows our project dates as a Gantt chart." |
| Connect a web service | "Write a JavaScript broker for this REST API, so K2 can look up customers." |
| Connect a .NET library | "Wrap this .NET library in a K2 service broker, with tests." |
| Move to another server | "Plan a K2 package of the loan app for UAT. List every dependency and setting I need to check." |
| Tidy up | "List everything that belongs to the trial app, then remove it after I confirm." |

More: [patterns and tools](docs/features.md) · [design gallery](skills/k2-builder/references/gallery.md) · [longer example requests](docs/qualification-prompts.md)

## What's inside

| Skill | Use it for |
|---|---|
| `k2-builder` | Whole apps: planning, building, checking, repairing and removing |
| `k2-smartbox-smartobjects` | Data kept in K2 |
| `k2-sql-smartobjects` | Data kept in SQL Server |
| `k2-smartforms` | Views, forms, rules, dashboards and browser tests |
| `k2-workflows` | Approvals, tasks, reminders and escalation |
| `k2-style-profiles` | Branding and navigation |
| `k2-smartforms-web-components` | Custom controls |
| `k2-jssp-service-brokers` | Web services, in JavaScript |
| `k2-dotnet-service-brokers` | .NET integrations |
| `k2-package-deployment` | Moving apps between servers |

The assistant writes a few short design files. The tools check them, turn them into K2 objects and deploy them, and refuse many common mistakes before anything reaches K2. Keep the design files in Git to rebuild or change the app later.

Treat each app as a strong first version. A K2 developer should review and test it, including who can see and do what, before it goes live. See [what has been tested and what hasn't](docs/phase-status.md).

## Benchmarks

Three open-weight models, each running on our own hardware, got the same short request three times: build a training course booking app with several attendees per booking, manager approval and a waiting list. Nobody helped them. Then 14 checks, mostly in a browser, used each finished app as staff and managers would.

This compares our worst complete round with the latest one.

| | Worst round, 1.18.10 | Latest round, 1.19.4 |
|---|---|---|
| **Apps that passed all 14 checks** | **3 of 9** | **9 of 9** |
| Qwen4 35B | 1 of 3 | 3 of 3 |
| Muse Glimmer 30B | 0 of 3 | 3 of 3 |
| Mistral 5 Nano preview | 2 of 3 | 3 of 3 |

Typical build, as the median of three:

| | Qwen4 35B | Muse Glimmer 30B | Mistral 5 Nano |
|---|---|---|---|
| Output tokens | 178,845 → **85,947** | 37,397 → **25,833** | 118,166 → **63,241** |
| Tool calls | 224 → **90** | 113 → **58** | 395 → **144** |
| Failed commands | 21 → **6** | 18 → **5** | 28 → **7** |
| Build time | 33 → **16 min** | 13 → **9 min** | 40 → **20 min** |
| Normalised time | 39 → **20 min** | 14 → **11 min** | 38 → **21 min** |

Normalised time is the time spent in tools and K2, plus output tokens at a fixed 100 per second. It makes different hardware easier to compare.

Read this with care. It's one small app and three builds per model, so it doesn't promise the same for yours. We also corrected the test between these rounds. One of the nine latest apps needed a second check, because our test browser's sign-in expired halfway. [Every build, and what we corrected](benchmark/results.md) · [Run it yourself](benchmark/README.md)

### NVIDIA checks

Every release package is checked with [NVIDIA SkillEvaluator](https://docs.nvidia.com/skills/skillevaluator/) before it's finished. It looks at structure, quality, security, secrets, personal data, licences and dependencies. Gitleaks also searches the whole Git history for secrets. A new serious finding stops the package, and so does a quality score below 80. Our ten skills score 80.5 to 87.5 out of 100.

The findings that remain are [listed with reasons](build/nvidia-reviewed.json): our compiled command-line tools, which a scanner can't look inside, checksums that it mistakes for keys, and one SVG check that our own test covers. It can read some PowerShell only in part. NVIDIA's default policy also refuses copyleft licences, so [our policy](build/nvidia-policy.yaml) allows GPL-3.0 and nothing else. This is our own use of NVIDIA's tool, not an endorsement by NVIDIA. [How it runs](docs/RELEASING.md#nvidia-checks)

## Sensitive work and digital sovereignty

Building an app reveals a lot about an organisation: its approval limits, roles, data and processes. With these skills and a model you host yourself, that information can stay on your own servers.

You aren't tied to one supplier or region either. The models above come from three:

| Model | Maker | Licence |
|---|---|---|
| [Qwen4 35B](https://huggingface.co/Qwen/Qwen4-35B-A3B) | Alibaba, China | Apache 2.0 |
| [Muse Glimmer 30B](https://huggingface.co/blog/muse-glimmer) | Meta, United States | Apache 2.0 |
| [Mistral 5 Nano](https://docs.mistral.ai/models/model-cards/mistral-5-nano) | Mistral AI, France. Pretrained jointly with NVIDIA | Mistral's own licence. [Large companies may need an agreement](https://www.infoworld.com/article/4263203/mistral-5-open-weight-models-put-a-1b-revenue-gate-on-enterprise-use.html) |

All three built the test app on local hardware, and all three can be swapped without changing the skills. That makes them candidates for sensitive or regulated work, but it isn't a security approval. Before you choose:

- **Ask three separate questions.** Who made the model, where does it run, and who can see your data? A European model in someone else's cloud can be less private than an American or Chinese one on your own server.
- **Close the other routes out.** Your coding assistant may have web search, telemetry or cloud features. Turn them off, or block outside access. Installing the build tools needs a download.
- **Limit what it can reach.** Use a developer VM with test data, not production records. Keep passwords out of prompts.
- **Get the decision made by the right people.** Your legal and security teams should check the licence, the model's origin and your sector's rules.

The apps themselves don't call an AI model unless you add one. Once built, they run in K2 like any other app.

## Make it yours

**We encourage you to fork this repository.** The skills know K2. Your fork can also know your organisation, so that every app starts from your standards:

- **Look and feel:** your Style Profile, page layouts, headers and wording
- **Rules:** naming, folders, roles, approval limits, audit fields and what needs sign-off
- **Systems:** your SmartObjects, service brokers, HR and finance lookups, and which to use when
- **Examples:** two or three apps you're proud of, as starting points
- **Checks:** your own rules in the tools, so a mistake is refused instead of only advised against

Start with this, in your fork:

> Read the skills in this repository. Then look at our two best K2 apps and our standards document. Suggest the smallest changes that would make new apps follow them. Show me the list before you edit anything.

Prefer a short fact or a working example to a long rule. Our own results improved when we cut the text people's assistants had to read. Then [test your changes](benchmark/README.md) with a request your teams would really make. Keep internal server names and passwords out of a public fork.

### A portal for power users

You could go further and use your fork behind an internal portal, where people who aren't developers build from templates you have approved:

1. Someone picks a template, such as "request and approval", and describes what they need.
2. The assistant fills in the design files, using only your approved data, styles and connections.
3. The tools check the design and deploy it to a development server.
4. The requester tries it. A K2 developer reviews it.
5. Your normal release process promotes it with K2 Package and Deployment.

The portal isn't part of this project, but the design files, checks and command-line tools are a base to build it on. Let the portal hold the deployment rights, not its users, and keep a person's approval before production.

If you improve something that would help everyone, please [send it back](skills/k2-builder/references/skill-feedback.md).

## Build

You need PowerShell 7.2+, Windows PowerShell 5.1, .NET Framework 4.8 Developer Pack, Python 3.12+, Node.js 22+, npm, Git and Microsoft Edge. The benchmark and manifest lookup need PowerShell 7.5.

```powershell
winget install --exact --id Gitleaks.Gitleaks
python -m pip install tiktoken skillevaluator==1.5.0
npm install --prefix "$HOME/.cache/k2-runtime" playwright-core axe-core
./build/package-skills.ps1
```

The package is written to `dist`. [Setup details](docs/setup.md) · [Release guide](docs/RELEASING.md)

## Install

The [quick start](#quick-start) has the commands. The installer checks the package's checksum and won't replace installed skills unless you add `-Force`, which backs them up first. Restart your assistant afterwards. [Connect to K2 by hand](docs/setup.md#first-connection) · [Roll back](docs/RELEASING.md#roll-back)

## Supportability

Under the maintainer’s agreement with Nintex Support, K2 supports the generated application artifacts when the tools run on individual developer VMs and the artifacts are deployed through P&D. Check your own support terms for custom code and external dependencies. [Nintex P&D considerations](https://help.nintex.com/en-US/nintexautomation/userguide/current/Content/PackageAndDeploy/PandD-Considerations.htm)

## Licence

[GPL-3.0-only](LICENSE)
