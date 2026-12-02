# Module Spec Template

Every module folder holds a `SPEC.md` created from this template by `bash scripts/new-module.sh`. A developer who has not read the BRD must be able to finish a task from the SPEC plus the interfaces it names.

Rules: keep the TL;DR under 8 lines, status of tasks lives in TASKS.md (no status column here), ids follow CLAUDE.md conventions. Placeholders `{{ID}}`, `{{PATH}}`, `{{LAYER}}`, `{{PHASE}}` are substituted by the script.

```markdown
# {{ID}} ({{PATH}})

> **TL;DR** Purpose: <!-- one line -->
> Path: {{PATH}} | Layer: {{LAYER}} | Phase: {{PHASE}}
> Needs: <!-- module IDs --> | Used by: <!-- module IDs -->
> Interfaces: <!-- endpoints / functions exposed, names only -->

## 1. Purpose and scope
Why this module exists.
- In scope: <!-- fill -->
- Out of scope: <!-- fill, name the sibling module that owns it -->

## 2. Traceability
BR/NFR IDs implemented: <!-- BR-01, BR-04 -->. TECH-PLAN sections: <!-- §3, §6 -->.

## 3. Dependencies
- Needs: <!-- module, and what is used from it -->
- Used by: <!-- module, and what it uses -->

## 4. Files
<!-- tree with one-line purpose per file -->

## 5. Task breakdown
Ordered top to bottom. Size: S < 1d, M 1-3d, L 3-5d. Status is tracked in TASKS.md.
| ID | Task | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|

## 6. Interfaces
Endpoints (match API-CONTRACT.md), public functions (match MODULE-INTERFACES.md), events, component props.

## 7. Rules, validation and edge cases
Business rules, state transitions, validation, error codes, concurrency, time zones, limits.

## 8. Security, privacy and audit
Roles allowed, PII handling, audit actions written.

## 9. Test scenarios
Each scenario maps to BR-nn. Cover happy, edge, failure and negative paths.
| ID | Type | Scenario | Expected | BR |
|---|---|---|---|---|

## 10. Definition of Done and open items
- [ ] All tasks in §5 are `done` in TASKS.md
- [ ] All scenarios in §9 are automated and passing
- [ ] Interfaces match API-CONTRACT.md / MODULE-INTERFACES.md
- [ ] TRACEABILITY.md rows updated
- [ ] No lint or type errors; no secrets or PII in code or logs
- [ ] Open items below are logged in OPEN-QUESTIONS.md
Open items: <!-- fill or "none" -->
```
