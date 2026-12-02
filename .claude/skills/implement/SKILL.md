---
name: implement
description: Implement exactly one task from TASKS.md with tests, following the module SPEC. Use only when the user types /implement <TASK-ID>.
disable-model-invocation: true
argument-hint: "<TASK-ID, e.g. BE-AUTH-03>"
---

# /implement <TASK-ID>: build one task

READ (nothing more until needed):
1. `grep "<TASK-ID>" TASKS.md` for the row (module, deps, status).
2. That module's `SPEC.md`: TL;DR, §5 row for this task, §6, §7, §9 scenarios for the task.
3. Only the `MODULE-INTERFACES.md` / `API-CONTRACT.md` sections the task touches (`grep -n "^### <MOD>"`).
4. Existing code in the module folder and its direct dependencies' public interfaces.
WRITE: code and tests in the module's folder (layout from CLAUDE.md), `TASKS.md` status, `docs/05-testing/TRACEABILITY.md` status.
DO NOT READ: other modules' internals, BRD (use the BR IDs in the spec), lockfiles.

## Steps
1. Stop if the task is not found, is `done`, or a dep is not `done`. Say which. Set status `doing`.
2. Write tests first for the scenarios this task covers (`T-<MOD>-nn`), then the code, using the stack and commands in CLAUDE.md.
3. Honour the contract. If the code needs an interface the contract lacks, update the contract first, then continue (tell the user).
4. Run the module's tests, then lint and type checks. Fix until green. Never weaken a test to pass.
5. No secrets or real PII in code, fixtures or logs. Handle the edge cases in SPEC §7.
6. Tick the SPEC §10 Definition of Done items this task completes. Set TASKS status `review` (or `done` if the user asked). Update TRACEABILITY test status.
7. Commit only if the user asks, with message `<TASK-ID>: <summary>`.

## Finish
Update STATE.md Last done / Next (`bash scripts/status.sh` shows the next unblocked tasks). Reply in 3 lines: what changed, test result, next task. Suggest `/sync-context` if this ended the session.
