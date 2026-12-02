# FDE Engagement Template (idea → deployed, token-lean)

A reusable repo for a Forward Deployed Engineer. It covers business planning, requirements, tech plan, modules, tests, implementation and deployment. Every phase has a doc, a Claude Code skill and an ID scheme, so Claude reads only what a task needs.

## Start a new client
1. Copy this folder to `<client>-project/` and run `git init` (or add it to the client's repo).
2. Edit the project name in [CLAUDE.md](CLAUDE.md).
3. Paste raw meeting notes into [docs/01-discovery/DISCOVERY-NOTES.md](docs/01-discovery/DISCOVERY-NOTES.md).
4. Run the skills in order, reviewing the output after each one.

## The loop
| Step | You do | Run | Produces |
|---|---|---|---|
| 1 | Business plan, requirement gathering, pain points, timeline | `/kickoff` | BUSINESS-PLAN, PAIN-POINTS, TIMELINE, OPEN-QUESTIONS |
| 2 | Formalise requirements | `/brd` | BRD.md with `BR-nn` IDs |
| 3 | Choose the stack | `/techplan` | TECH-PLAN.md, DECISIONS.md, CLAUDE.md filled in |
| 4 | Split into modules | `/modules` | MODULES.md, TASKS.md, contracts, one SPEC.md per module |
| 5 | Detail each module | `/spec <MOD>` | `<module>/SPEC.md` with tasks and test scenarios |
| 6 | Plan tests | `/testplan` | TEST-STRATEGY, TRACEABILITY, UAT-PLAN |
| 7 | Build | `/implement <TASK-ID>` | code, tests, TASKS.md status |
| 8 | Ship | `/deploy-check` | go/no-go report, CI and deploy files |
| - | End of session | `/sync-context` | CLAUDE.md and STATE.md refreshed |
| - | Anytime | `/status` | phase, task counts, next 3 tasks |

## Why it is cheap on tokens
- CLAUDE.md is a short router. It points to files instead of holding content.
- Every doc has a `TL;DR` block at the top and stable IDs, so `grep` replaces full reads.
- One source of truth per fact (status in TASKS.md, module facts in MODULES.md and SPEC.md, contracts in docs/03-architecture).
- Skills are user-triggered and list exactly what to read and write.
- Checks that need no judgement run as shell scripts in [scripts/](scripts/).

## Layout
```
CLAUDE.md  STATE.md  TASKS.md  DECISIONS.md  OPEN-QUESTIONS.md
docs/00-business … 06-deploy   templates/
src/  tests/  deploy/          (stack-specific, defined by /techplan)
scripts/  .claude/settings.json  .claude/skills/
```

## Reference
A finished example of this pattern is in `../After Code` (BRD, tech plan, per-module SPEC.md, contracts).
