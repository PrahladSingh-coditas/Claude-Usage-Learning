---
name: spec
description: Write the complete SPEC.md for one module, with tasks, rules and test scenarios. Use only when the user types /spec <MODULE-ID>.
disable-model-invocation: true
argument-hint: "<MODULE-ID, e.g. AUTH>"
---

# /spec <MODULE-ID>: detail one module

READ: the module's row in `docs/04-modules/MODULES.md`; its `SPEC.md`; BRD rows it traces (`grep -E "BR-(nn|nn)" docs/02-requirements/BRD.md`); its subsection in `docs/03-architecture/API-CONTRACT.md` and `MODULE-INTERFACES.md`, plus the interface sections of its dependencies only; `TECH-PLAN.md` sections it cites.
WRITE: that module's `SPEC.md`, `TASKS.md` (rows for this module), contract files if an interface is added, `OPEN-QUESTIONS.md`.
DO NOT READ: other modules' specs, code outside this module.

## Steps
1. Stop and ask if `$ARGUMENTS` is not a registered module ID.
2. Complete every section of SPEC.md per `docs/templates/SPEC_TEMPLATE.md`. Keep the TL;DR under 8 lines.
3. Task breakdown: ordered top to bottom, each task S/M/L with acceptance criteria that can be checked by a test. Split anything over L. Sync the rows into TASKS.md (same IDs, no renumbering of existing ones).
4. Rules and edge cases: state transitions, validation, error codes (from API-CONTRACT), concurrency, time zones, limits, empty/large inputs.
5. Test scenarios section 9: for every BR it traces, at least one happy, one edge, one failure and one negative (permission or invalid input) scenario, IDs `T-<MOD>-nn`. Add the test IDs to TRACEABILITY.md and set status `planned`.
6. If the spec needs an interface not in the contract, change the contract first (contract wins), then the spec.
7. Anything undecided goes to OPEN-QUESTIONS and spec section 10, not guessed.

## Finish
Update STATE.md Last done / Next (next module in dependency order, or `/testplan` when all specs exist). Run `bash scripts/lint-docs.sh`. Reply: task count, scenario count, open questions.
