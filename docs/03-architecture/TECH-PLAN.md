# Tech Plan

> **TL;DR** <!-- fill: stack in one line | hosting | data store | auth | main architectural risk | status -->
> Written by `/techplan` from the BRD. Once approved, CLAUDE.md "Stack / Layout / Commands" is filled from sections 1, 4 and 9.

## 1. Decision log (stack)
| Area | Decision | Why (tie to BR/NFR) | Alternatives rejected |
|---|---|---|---|
| Backend | | | |
| Frontend | | | |
| Database | | | |
| Auth | | | |
| Hosting / infra | | | |
| CI/CD | | | |
| Observability | | | |
| Testing tools | | | |

## 2. Architecture
<!-- fill: components and how they talk. Add a mermaid or ASCII diagram. Keep it to one page. -->

## 3. Data model
Entities, keys, relationships, retention. One owner module per table (see MODULE-INTERFACES.md). <!-- fill -->

## 4. Repo layout
<!-- fill: exact folder tree under src/, tests/, deploy/. Where each module's folder and SPEC.md live, where unit tests live. -->

## 5. Integrations
| System | Direction | Protocol | Auth | Failure behaviour |
|---|---|---|---|---|

## 6. Security and privacy
Authn/authz model, secrets handling, PII handling, audit trail, compliance items. <!-- fill -->

## 7. Non-functional approach
How each NFR in the BRD is met (performance, availability, backup, monitoring). <!-- fill -->

## 8. Roadmap phases
| Phase | Goal | Modules | Exit criteria |
|---|---|---|---|

## 9. Commands
Run, test, lint, build, migrate, deploy. <!-- fill: exact commands, copied into CLAUDE.md -->

## 10. Risks and open decisions
Link to OPEN-QUESTIONS.md IDs. <!-- fill -->
