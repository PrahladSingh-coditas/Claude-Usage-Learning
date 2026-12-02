# API Contract

> **TL;DR** The contract between layers (and between this system and outside callers). It wins over any SPEC.md. Change it first, then the specs. Written by `/modules`.

## 1. Conventions
- Base path and versioning: <!-- fill, e.g. /api/v1 -->
- Auth: <!-- fill: session cookie / bearer token, CSRF, roles -->
- Time: UTC ISO-8601 on the wire. State the display time zone if fixed.
- IDs: <!-- fill: UUID / int -->
- Pagination: <!-- fill: cursor or page, default and max size -->
- Idempotency: <!-- fill: which POSTs, header name -->

## 2. Error envelope
```json
{ "error": { "code": "VALIDATION_FAILED", "message": "human readable", "details": null, "fields": { "email": "invalid" } } }
```
| Code | HTTP | Meaning |
|---|---|---|
| VALIDATION_FAILED | 400 | Input invalid |
| UNAUTHENTICATED | 401 | No or expired session |
| FORBIDDEN | 403 | Role not allowed |
| NOT_FOUND | 404 | Missing or hidden |
| CONFLICT | 409 | State or uniqueness clash |

## 3. Shared types
<!-- fill: reusable response shapes -->

## 4. Endpoints by module
<!-- One subsection per module: `### <MOD>`. One table each. -->
| Method | Path | Roles | Request | Response | Errors | BR |
|---|---|---|---|---|---|---|

## 5. Events / webhooks
| Event | Producer | Consumers | Payload (IDs only) |
|---|---|---|---|
