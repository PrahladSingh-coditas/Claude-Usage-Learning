# Module Spec Template

Every module and folder in `BE/` and `FE/` has a `SPEC.md` that follows this template. A spec must be detailed enough that a developer who has not read the BRD can pick up a sub-task and finish it end to end.

**Sources of truth** (read before starting any task):

- [BRD.md](BRD.md): the business requirements (BR-xx IDs).
- [techStackImplementation.md](techStackImplementation.md): stack decisions, architecture, data model, alert engine.
- [BE/API-CONTRACT.md](BE/API-CONTRACT.md): the HTTP contract shared by backend and frontend. If a spec and the contract disagree, the contract wins. Change the contract first, then the specs.

## Task ID convention

`<LAYER>-<MODULE>-<NN>`, for example `BE-APPT-04` or `FE-GATE-02`. IDs are stable. Never renumber. Use the ID in branch names, merge request titles and the tracker. Each task is a row in the "Task breakdown" table and can be handed to one developer as a sub-task.

Size: **S** = under 1 day, **M** = 1 to 3 days, **L** = 3 to 5 days. A task larger than L must be split before it is picked up.

## Template

```markdown
# <Module name> (<path>)

| Item | Detail |
|---|---|
| Module ID | e.g. APPT |
| Path | e.g. BE/app/appointments/ |
| Layer | Backend / Frontend |
| Roadmap phase | 0 to 6, from techStackImplementation.md Section 18 |
| Suggested skills | e.g. FastAPI, SQLAlchemy, Postgres |
| Status | Not started / In progress / Done |

## 1. Purpose
What this module does and why it exists, in a few sentences.

## 2. Traceability
BRD requirements (BR-xx) and tech-plan sections this module implements.

## 3. Dependencies
- Needs: modules that must exist first, and what is used from each.
- Used by: modules that consume this one.

## 4. Folder contents
File tree with a one-line purpose per file. Files to be created by this module's tasks.

## 5. Scope
In scope / Out of scope (explicit, to prevent overlap with sibling modules).

## 6. Task breakdown
| ID | Task | Details | Acceptance criteria | Depends on | Size |
Ordered so that the list can be worked top to bottom.

## 7. Interfaces
Endpoints, public service functions, events, component props, hooks. Whatever other modules or the other layer rely on.

## 8. Rules, validation and edge cases
Business rules, state transitions, validation, error codes, concurrency, time zone handling.

## 9. Security, privacy and audit
Roles allowed, PII handling, audit actions written.

## 10. Testing requirements
Unit, integration, contract, E2E and accessibility cases that must exist.

## 11. Definition of Done
Checklist. Includes the global DoD from the layer's root SPEC.md.

## 12. Open items and assumptions
Anything still undecided, with a pointer to techStackImplementation.md Section 19 or BRD Section 11.
```
