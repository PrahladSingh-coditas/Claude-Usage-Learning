---
name: brd
description: Write the Business Requirements Document with stable BR/NFR IDs from the pain points and business plan. Use only when the user types /brd.
disable-model-invocation: true
---

# /brd: requirements

READ: `docs/01-discovery/PAIN-POINTS.md`, `docs/00-business/BUSINESS-PLAN.md`, open rows of `OPEN-QUESTIONS.md`.
WRITE: `docs/02-requirements/BRD.md`, `docs/01-discovery/PAIN-POINTS.md` (fill "Fixed by (BR)"), `docs/05-testing/TRACEABILITY.md` (one row per BR/NFR, status `planned`, module and tests empty), `OPEN-QUESTIONS.md`.
DO NOT READ: code, deploy docs.

## Steps
1. Every `High` pain point must map to at least one BR. List any that do not and ask why.
2. Functional requirements: one `BR-nn` per row, atomic, testable, with MoSCoW priority, source `PP-nn` and acceptance criteria written as observable behaviour. No solution or technology words.
3. Non-functional: `NFR-nn` rows with measurable targets (numbers, not adjectives).
4. Fill roles, business rules, data and integrations at business level, assumptions, out of scope.
5. Requirements the notes do not support go to OPEN-QUESTIONS, not into the BRD.
6. TL;DR: product line, roles, count of Must BRs, main NFRs, status Draft.
7. Do not mark the BRD approved. Sign-off is the client's action. Tell the user to get it.

## Finish
STATE.md: `Phase: 1-requirements`, Next = review and sign-off, then `/techplan`. Run `bash scripts/lint-docs.sh` (it checks BR coverage in TRACEABILITY). Reply with BR/NFR counts and open blockers.
