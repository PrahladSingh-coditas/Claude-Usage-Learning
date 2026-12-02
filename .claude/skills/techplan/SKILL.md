---
name: techplan
description: Choose the tech stack and architecture from the BRD, record decisions, and fill CLAUDE.md stack/layout/commands. Use only when the user types /techplan.
disable-model-invocation: true
argument-hint: "[optional: stack constraints, e.g. 'Python + React, on-prem']"
---

# /techplan: tech stack and architecture

READ: `docs/02-requirements/BRD.md` (TL;DR, sections 3, 5, 7), `docs/00-business/BUSINESS-PLAN.md` section 6 (constraints), `$ARGUMENTS`.
WRITE: `docs/03-architecture/TECH-PLAN.md`, `DECISIONS.md`, `OPEN-QUESTIONS.md`, `CLAUDE.md` (Stack / Layout / Commands block only).
DO NOT READ: code, test docs.

## Steps
1. Client constraints (approved tech, hosting, compliance) win. If none are stated, ask once with AskUserQuestion for the 2-3 choices that most change the design (hosting, language/framework, database).
2. For each area in TECH-PLAN section 1 pick one option, with a reason tied to a BR/NFR. Prefer boring, well-known tools the team can run. One recommendation per area, no survey.
3. Architecture: components and flows on one page (ASCII or mermaid). Data model at entity level with one owner module per table.
4. Define the exact repo layout under `src/`, `tests/`, `deploy/` including where each module's folder and its SPEC.md go, and where unit tests live.
5. Security, NFR approach, integrations (with failure behaviour), roadmap phases (Phase 0 = skeleton and CI, then vertical slices by BR priority).
6. Section 9 Commands: exact run, test, lint, build, migrate, deploy commands. Copy them, the stack summary and the layout summary into CLAUDE.md, replacing every `TBD`.
7. Add one `DECISIONS.md` row per significant choice. Unconfirmed items go to OPEN-QUESTIONS.

## Finish
STATE.md: `Phase: 2-techplan`, Next = approval, then `/modules`. Run `bash scripts/lint-docs.sh`. Reply with the stack in one line and the decisions that need client confirmation.
