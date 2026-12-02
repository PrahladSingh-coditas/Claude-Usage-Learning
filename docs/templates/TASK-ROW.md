# Task Row Template

> **TL;DR** One task = one row in TASKS.md and one row in the module SPEC.md §5. Same ID in both.

Row in TASKS.md:
```
| BE-AUTH-01 | AUTH | Password hashing and login endpoint | M | - | todo |
```
Columns: `ID | Module | Title | Size | Deps (task IDs, comma separated, or -) | Status`.

- ID: `<LAYER>-<MOD>-<NN>`. Layers: `BE`, `FE`, `DB`, `OPS`, `QA`, `DOC`. Never renumber; retire by marking `done` or deleting the row and leaving the number unused.
- Size: S < 1 day, M 1-3 days, L 3-5 days. Split anything larger.
- Status flow: `todo → doing → review → done` (or `blocked`, with a reason in OPEN-QUESTIONS.md).
- Branch and commit prefix: the task ID.
- Detail (acceptance criteria, dependencies) lives only in the module SPEC.md §5.
