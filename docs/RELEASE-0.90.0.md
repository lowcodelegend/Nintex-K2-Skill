# K2 skill context report · 0.90.0

The ten maintained skills now use **4,814 core tokens**, down from 16,227 (70.3%). The six skills for a styled SQL, Forms, Web Component and workflow application use **3,431**, down from 12,241 (72.0%). The builder plus the service-case recipe costs 1,479 before any other files or command output. The retired case-management skill is excluded on both sides.

| Skill | Previous core | Current core | Reduction | Optional references |
|---|---:|---:|---:|---:|
| k2-builder | 2,475 | 749 | 69.7% | 9,946 |
| k2-dotnet-service-brokers | 814 | 369 | 54.7% | 484 |
| k2-jssp-service-brokers | 922 | 328 | 64.4% | 559 |
| k2-package-deployment | 1,265 | 392 | 69.0% | 2,694 |
| k2-smartbox-smartobjects | 985 | 294 | 70.2% | 1,379 |
| k2-smartforms | 2,073 | 634 | 69.4% | 19,786 |
| k2-smartforms-web-components | 1,465 | 472 | 67.8% | 2,289 |
| k2-sql-smartobjects | 1,721 | 508 | 70.5% | 6,097 |
| k2-style-profiles | 2,432 | 439 | 81.9% | 9,535 |
| k2-workflows | 2,075 | 629 | 69.7% | 8,820 |

## How to use the measurements

The counts use tiktoken o200k_base on LF-normalized UTF-8, including SKILL.md frontmatter. Each file is counted independently. This estimates text size. Actual context and billing depend on the client, repeated reads, tool results, cached context and conversation history. The short listing format still uses approximately 230 tokens. Optional Markdown now totals 61,589 across 63 files, down from 62,568 across 43. Loading every document would cost 66,403. The gain comes mainly from selectively opening only relevant instructions.

| Checked at packaging | Baseline | Installed | Maximum |
|---|---:|---:|---:|
| Ten core files | 16,227 | 4,814 | 8,000 |
| Six application skills | 12,241 | 3,431 | 5,000 |
| Largest individual reference | 9,430 | 1,940 | 2,000 |
| Service-case recipe | 1,123 | 730 | 800 |

Run from the repository using Python 3.10+ with tiktoken (tested 0.14.0). The package script checks the full source suite before replacing a release directory. The checker also verifies the configured skill inventory, Markdown links, reachable references and balanced fences.

```powershell
python build/measure-skills.py --check
python build/measure-skills.py --check --root "$HOME/.codex/skills" --json "$HOME/K2SkillMetrics/installed.json"
```

For verbose text commands, pipe standard output through the installed builder's scripts/summarize-k2.ps1 with -Log and a new private path. Keep diagnostic streams separate. Check command success and inspect the original output before reporting individual identifiers. Avoid using this filter on machine-readable output. A replay of the prior service-case Apply run consumed 1,761 console tokens instead of 9,326 (81.1% less). Its full log matched after normalization. This is one measured run. It excludes tool formatting and diagnostic streams.

## Verification

All ten skills passed skill-creator validation. The old installed baseline failed the new budgets as expected. The full package built with its specialist tests. All 282 archive entries matched installed files. The negative output test retained failure, errata and unknown messages. A local Generate run produced the expected ten Views, four Forms, integrated workflow manifest, Gantt ZIP and palette. No new application was deployed. See [0.89.0](RELEASE-0.89.0.md) for the earlier live tests and browser limitations.

[Package](../dist/0.90.0/k2-skills-0.90.0-win-x64.zip) · [Budget checker](../build/measure-skills.py) · [Output filter](../skills/k2-builder/scripts/summarize-k2.ps1)

The installer backed up each active skill. See K2SkillMetrics/install-090.log under the current user profile for exact backup IDs. Restore individual skills with the repository installer using -RollbackSkill and -BackupId. No source commit or push was made.
