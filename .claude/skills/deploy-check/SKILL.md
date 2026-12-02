---
name: deploy-check
description: Evaluate release readiness against the checklist and draft CI/deploy files. Reports go/no-go, never deploys. Use only when the user types /deploy-check.
disable-model-invocation: true
argument-hint: "[optional: target env, e.g. stage | prod]"
---

# /deploy-check [env]: deployment and end-to-end verification

READ: `docs/06-deploy/RELEASE-CHECKLIST.md`, `docs/06-deploy/ENVIRONMENTS.md`, `docs/05-testing/TRACEABILITY.md`, `docs/05-testing/TEST-STRATEGY.md` §4, output of `bash scripts/status.sh` and `bash scripts/lint-docs.sh`, `TECH-PLAN.md` §1, §9.
WRITE: `docs/06-deploy/*` gaps, `deploy/*` (Dockerfiles, compose or IaC, CI pipeline) when missing, `OPEN-QUESTIONS.md`.
DO NOT READ: module specs or source, unless a failing check needs it.

## Steps
1. Evaluate each checklist item as pass / fail / unknown with evidence (command output, file path). Run the test, lint and build commands from CLAUDE.md. Do not guess; mark unknown.
2. TRACEABILITY: list Must BRs without passing tests. TASKS: list rows not `done`.
3. Draft missing pipeline and deploy files in `deploy/` per TECH-PLAN §1 and §9 (CI runs lint, tests, build, scan; deploy job gated by approval). Use env vars, never secrets. Fill ENVIRONMENTS.md variable table from the code's config.
4. Fill RUNBOOK.md (service map, monitoring, troubleshooting) and HANDOVER.md from what exists. Mark what the client must supply.
5. Smoke test plan: list the 3-5 post-deploy checks (health endpoint, login, one critical journey).

## Guardrails
Never run deploy, migrate or push commands against stage/prod, and never touch real data. Producing the report and files is the job; the user performs the deploy after the explicit approval recorded in DECISIONS.md.

## Finish
Output a go/no-go table: blockers, risks, unknowns. STATE.md Phase `6-deploy`. Reply with the verdict in 3 lines.
