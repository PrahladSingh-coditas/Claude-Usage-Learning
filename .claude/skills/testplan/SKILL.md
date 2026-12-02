---
name: testplan
description: Plan tests: project-wide strategy, traceability and UAT, or refine one module's test scenarios. Use only when the user types /testplan.
disable-model-invocation: true
argument-hint: "[optional: MODULE-ID to refine only that module's scenarios]"
---

# /testplan [MODULE-ID]: test cases and scenarios

## With a module ID
READ: that module's `SPEC.md` (§2, §5-§9), its BRD rows, `docs/05-testing/TEST-STRATEGY.md` TL;DR and §3.
WRITE: that SPEC §9, `docs/05-testing/TRACEABILITY.md` rows.
Check: every traced BR has happy, edge, failure and negative scenarios; security and audit rules in §8 each have a test; each scenario states setup, action, expected result. Add missing ones with the next `T-<MOD>-nn`.

## Without arguments (project level)
READ: `docs/02-requirements/BRD.md`, `docs/03-architecture/TECH-PLAN.md` (§1 testing tools, §7), `docs/05-testing/TRACEABILITY.md`, `docs/04-modules/MODULES.md`. Do not open module specs unless a gap needs checking (`grep "T-" <path>/SPEC.md`).
WRITE: `docs/05-testing/TEST-STRATEGY.md` (levels, tools from TECH-PLAN, data, environments, exit criteria), `docs/05-testing/UAT-PLAN.md` (business-language scenarios from BRD acceptance criteria, one or more per Must BR), `docs/05-testing/TRACEABILITY.md`.
Also list: BRs with no tests (gaps), and NFRs needing a non-functional test (load, security scan, accessibility) with a target from the BRD.

## Finish
STATE.md Phase `4-testplan` when run at project level, Next = `/implement <first task>`. Run `bash scripts/lint-docs.sh`. Reply with gaps found and fixed, scenario totals.
