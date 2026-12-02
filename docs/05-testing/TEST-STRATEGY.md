# Test Strategy

> **TL;DR** <!-- fill: levels used | tools | where tests live | coverage target | release exit criteria -->
> Module-level scenarios live in each SPEC.md §9 (`T-<MOD>-nn`). This file holds only the cross-cutting rules. Coverage of requirements is in TRACEABILITY.md.

## 1. Levels
| Level | Scope | Tool | Runs when | Owner |
|---|---|---|---|---|
| Unit | functions, pure logic | | every commit | dev |
| Integration | module + DB / queue | | every PR | dev |
| Contract | API-CONTRACT vs implementation | | every PR | dev |
| End-to-end | critical user journeys | | nightly / pre-release | dev |
| Non-functional | performance, security, accessibility | | pre-release | dev |
| UAT | business scenarios (UAT-PLAN.md) | manual | pre go-live | client |

## 2. Test data and environments
Synthetic data only. No real PII. How data is seeded and reset. <!-- fill -->

## 3. Conventions
- Test IDs `T-<MOD>-nn`, each mapped to at least one `BR-nn`.
- Every scenario type per module: happy, edge, failure, negative (permissions/invalid input).
- A bug fix starts with a failing test.

## 4. Exit criteria (release gate)
- All Must-have BRs have passing tests (TRACEABILITY.md has no gaps).
- No open Sev-1/Sev-2 defects. Coverage target: <!-- fill -->.
- UAT signed off.

## 5. Defect handling
Severity scale, triage owner, SLA. <!-- fill -->
