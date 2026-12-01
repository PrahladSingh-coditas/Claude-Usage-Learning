# Backend (BE/): Root Spec

| Item | Detail |
|---|---|
| Layer | Backend |
| Stack | Python 3.12, FastAPI, Pydantic v2, SQLAlchemy 2.0 (async in API, sync in Celery), Alembic, PostgreSQL 16 (`pgcrypto`, `citext`), Celery 5 + beat, Redis 7 |
| Contract | [API-CONTRACT.md](API-CONTRACT.md) |
| Sources | [../BRD.md](../BRD.md), [../techStackImplementation.md](../techStackImplementation.md), [../SPEC_TEMPLATE.md](../SPEC_TEMPLATE.md) |

## 1. Purpose

The backend owns all business rules, state, time and alert logic. The frontend is a thin client: **no business logic lives in the frontend** and none lives in routers. The database clock (`now()`) is the source of truth for time. Every state-changing action writes an audit row in the same transaction.

## 2. Module index

Each folder has its own `SPEC.md` with the task list. Task IDs are `BE-<MODULE>-NN`.

| Module ID | Folder | Spec | Phase | What it owns |
|---|---|---|---|---|
| APP | [app/](app/SPEC.md) | app/SPEC.md | 0 | App factory (`main.py`), middleware, router registration, package layout rules |
| CORE | [app/core/](app/core/SPEC.md) | | 0 | Config, DB engines, security primitives, IST time helpers, logging, metrics, error envelope, base repository and service classes |
| MIG | [migrations/](migrations/SPEC.md) | | 0 to 5 | Alembic setup, DB roles, extensions, every schema migration, triggers |
| WORKER | [app/worker/](app/worker/SPEC.md) | | 0 | Celery app, beat schedule, queue routing, task conventions |
| AUTH | [app/auth/](app/auth/SPEC.md) | | 1 | Login, sessions, CSRF, password policy, lockout, email verification, password reset |
| USERS | [app/users/](app/users/SPEC.md) | | 1 | TA signup record, TA approval, Security accounts |
| AUDIT | [app/audit/](app/audit/SPEC.md) | | 1 | Hash-chained writer, verifier, audit query API |
| CLI | [app/cli/](app/cli/SPEC.md) | | 1 | `create-first-ta`, `unlock-user`, `verify-audit`, `purge`, `seed` |
| SET | [app/settings/](app/settings/SPEC.md) | | 2 | `app_settings` store, typed accessors, settings API |
| APPT | [app/appointments/](app/appointments/SPEC.md) | | 2 | Appointment CRUD, reschedule, cancel, duration extension, state machine, PII encryption |
| VISIT | [app/visits/](app/visits/SPEC.md) | | 3 | Gate API, check-in, check-out, corrections, variance, inside list |
| NOTIF | [app/notifications/](app/notifications/SPEC.md) | | 4 | Outbox, MSG91 WhatsApp and SMS adapters, email sender |
| ALERT | [app/alerts/](app/alerts/SPEC.md) | | 4 | Overdue monitor, alert state machine, acknowledge and remarks, SSE |
| REPORT | [app/reports/](app/reports/SPEC.md) | | 5 | Daily log, CSV, XLSX, PDF |
| RET | [app/retention/](app/retention/SPEC.md) | | 5 | Nightly purge job |
| TEST | [tests/](tests/SPEC.md) | | 0 to 6 | Test infrastructure, fixtures, RBAC matrix test, contract tests |

Deployment files (Dockerfile, Compose, Nginx, monitoring) live in a separate `deploy/` folder owned by DevOps. They are not specified here. The `BE/` Dockerfile and the Prometheus metrics the backend must expose are specified in CORE and APP.

## 3. Dependency graph and build order

```
CORE ─► MIG ─► AUDIT ─► AUTH ─► USERS ─► CLI
  │                 │
  ├─► WORKER        └──────────────────────────────────────────┐
  │                                                            ▼
  └─► SET ─► APPT ─► VISIT ─► ALERT ◄── NOTIF ──► (email also used by AUTH, USERS)
                          │       │
                          └───────┴─► REPORT ─► RET
```

Parallel work is possible once CORE, MIG and the AUDIT writer interface are in place. Interfaces between modules are Python service functions plus the HTTP contract, so a team can stub a neighbour while it is being built.

| Phase | Modules | Exit criteria (from the tech plan, Section 18) |
|---|---|---|
| 0 Foundations | APP, CORE, MIG (base), WORKER (scaffold), TEST (scaffold) | CI green, empty app served over HTTPS on staging |
| 1 Auth and users | AUTH, USERS, AUDIT, CLI | All auth flows tested, audit chain verified |
| 2 Appointments | SET, APPT | RBAC tests pass, TA journey demo-able |
| 3 Security gate | VISIT | Gate flow demo-able |
| 4 Alerts | NOTIF, ALERT | Alert latency under 60 s on staging, WhatsApp to SMS fallback proven |
| 5 Reports and retention | REPORT, RET | Purge dry-run reviewed |
| 6 Hardening | all | Scan fixes, load test, UAT |

## 4. Layering rules (apply to every module)

```
router.py   ──►  service.py  ──►  repository.py  ──►  models.py
(HTTP only)      (rules, tx)       (queries only)      (SQLAlchemy)
schemas.py = Pydantic request/response models.  deps.py = FastAPI dependencies.
```

1. **Router**: parse, authorise (`require_role`), call one service function, serialise. No SQL, no business rules.
2. **Service**: owns the transaction, takes row locks, applies state rules, calls the audit writer, publishes events **after commit**. Raises typed domain exceptions (`InvalidStateError`, `NotFoundError`) which the error handler turns into the envelope.
3. **Repository**: queries only. No commits.
4. **Cross-module calls** go through the other module's `service.py` public functions, never its repository or models.
5. Services must be unit-testable without HTTP.

## 5. Standard module folder

```
<module>/
  SPEC.md
  __init__.py
  router.py        # APIRouter, prefix and tags
  schemas.py       # Pydantic v2 models (extra="forbid" on requests)
  service.py       # business rules and transactions
  repository.py    # queries
  models.py        # SQLAlchemy models (only where the module owns tables)
  deps.py          # FastAPI dependencies (optional)
  errors.py        # module exceptions and error codes (optional)
```

Not every module has every file. Modules without HTTP (notifications, retention) have no router.

## 6. Global rules

| Topic | Rule |
|---|---|
| Time | Store `timestamptz` (UTC). IST helpers only from `core.time`. "Today" is an explicit IST range. Never call `datetime.now()` in business code. Use the DB clock or the injected clock |
| Errors | Single envelope from API-CONTRACT.md 1.1. New error codes are added to the contract first |
| Validation | Pydantic strict models with `extra="forbid"`. Server validation is authoritative |
| PII | Interviewee phone, email and Aadhaar last 4 are encrypted columns. Never logged. Never in Celery arguments, Redis keys or values, audit `data`, metrics labels or error messages |
| Audit | Every action in API-CONTRACT.md Section 6 writes an audit row in the same transaction through `audit.service.record()` |
| Concurrency | `SELECT ... FOR UPDATE` on the appointment row for every state transition |
| Pagination | Cursor based, stable sort with a unique tiebreaker (`id`) |
| Logging | `structlog` JSON, with request ID and user ID. A logging filter masks phone, email and Aadhaar-like patterns |
| Config | `pydantic-settings`. Secrets from Docker secret files. No secret in the image or the repo |
| Typing | `mypy --strict` on `app/` |
| Style | `ruff` lint and format |

## 7. Global Definition of Done (applies to every task)

- [ ] Code follows the layering rules and the standard module folder.
- [ ] Endpoints match API-CONTRACT.md exactly (OpenAPI diff reviewed). Contract changes are in the same merge request.
- [ ] RBAC enforced with `require_role` and covered by the RBAC matrix test.
- [ ] Audit rows written for every state change listed in API-CONTRACT.md Section 6.
- [ ] No PII in logs, Celery args, Redis or audit `data`.
- [ ] Unit tests for rules, integration tests against real Postgres and Redis (testcontainers). Coverage on the module's `service.py` is 80% or higher.
- [ ] `ruff`, `mypy --strict`, `pytest` green in CI. `bandit` and `pip-audit` clean.
- [ ] Alembic migration is backward compatible (expand, then contract) and reviewed.
- [ ] The module's `SPEC.md` task rows are updated (status) and any deviation is written into section 12 of that spec.
- [ ] One reviewer approved and the pipeline is green.

## 8. How to pick up a task

1. Read the module's `SPEC.md`, the matching API-CONTRACT.md section, and the BRD requirements it lists.
2. Check "Depends on" for the task. If a dependency is not merged, code against its documented interface and stub it.
3. Branch name `be/<TASK-ID>-short-name`. Merge request title starts with the task ID.
4. Tick the acceptance criteria in the merge request description.

## 9. Cross-cutting risks owned by this layer

| Risk | Owner module |
|---|---|
| Alerts failing silently | ALERT (monitor, dead-man's switch metric), NOTIF (outbox visibility) |
| Double check-in or double alert | VISIT, ALERT (row locks, unique constraints, idempotent scan) |
| PII leakage | CORE (log masking), APPT (encryption and masking), WORKER (IDs only) |
| Audit tampering | AUDIT, MIG (DB roles and triggers) |
| Clock drift | CORE (DB clock), ALERT (metric), deploy (chrony) |
