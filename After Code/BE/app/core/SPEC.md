# Core platform (BE/app/core/)

| Item | Detail |
|---|---|
| Module ID | CORE |
| Path | BE/app/core/ |
| Layer | Backend |
| Roadmap phase | 0 Foundations |
| Suggested skills | Python 3.12 typing, pydantic-settings, SQLAlchemy 2.0 async and sync, PostgreSQL pgcrypto, structlog, Prometheus, Redis pub/sub |
| Status | Not started |

## 1. Purpose

CORE is the shared platform every other backend module builds on: configuration, database sessions and the transaction hooks, the clock and IST time helpers, the error types, password and token primitives, column encryption, the event publisher, pagination, logging with PII masking, metrics, and the base classes for repositories. It contains no business rules. Its job is to make the global rules in BE/SPEC.md Section 6 (time, PII, errors, audit, concurrency) easy to follow and hard to break.

## 2. Traceability

- BRD: Section 9 (IST time zone, encryption in transit and at rest, audit, alert reliability), BR-35, BR-36 (infrastructure for audit and purge).
- Tech plan: 3 (stack), 5.3 (time handling), 5.4 (conventions), 6.2 (column encryption), 7.3 (events, SSE), 8.2 (Argon2id), 12.7 (log masking), 13 (metrics).
- Interfaces: BE/MODULE-INTERFACES.md, CORE table and Section 3 (events).

## 3. Dependencies

- Needs: nothing inside the backend. Needs Postgres 16 with `pgcrypto` (created by MIG 0001) and Redis 7.
- Used by: every module. APP uses config, logging, metrics, errors. WORKER uses `sync_session`, events and config.

## 4. Folder contents

```
core/
  __init__.py
  config.py        # Settings (pydantic-settings), grouped sub-models, *_FILE secret loading
  db.py            # async engine and sessions, sync engine and sync_session(), independent_session(), commit hooks
  clock.py         # Clock protocol, SystemClock, FrozenClock
  time.py          # IST helpers
  errors.py        # AppError hierarchy
  ids.py           # new_id()
  security.py      # Argon2id, tokens, constant-time compare
  crypto.py        # encrypt_text, decrypt_text, EncryptedText TypeDecorator, key ring
  events.py        # publish_after_commit, Redis publisher, subscribe() for SSE
  pagination.py    # cursor encode and decode, Page[T]
  logging.py       # structlog setup, PII masking, request_id context var
  metrics.py       # Prometheus registry and named metrics
  deps.py          # get_current_user, require_role, require_csrf (shim to AUTH)
  base.py          # BaseRepository, base declarative Base with naming convention, TimestampMixin
```

## 5. Scope

In scope: everything listed above, plus unit tests for each file.

Out of scope: session cookies and login (AUTH), the audit writer (AUDIT), Celery setup (WORKER), business tables, SQL migrations (MIG). CORE defines the SQLAlchemy `Base` and naming convention, but MIG owns the migration files.

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-CORE-01 | `config.py`: settings | `Settings(BaseSettings)` with nested groups: `env` (`dev`, `test`, `staging`, `production`), `database` (`DATABASE_URL` for `app_rw`, `DATABASE_URL_MIGRATOR`, `DATABASE_URL_PURGE`, pool size and timeouts), `redis` (`REDIS_URL`), `security` (`ENCRYPTION_BACKEND` = `pgcrypto` or `aesgcm`, `ENCRYPTION_KEYS_FILE`, `CSRF_SECRET_FILE`), `web` (`BASE_URL`, `TRUSTED_PROXIES`, `COOKIE_SECURE`), `mail` (SMTP host, port, user, password file, from address), `auth` (see AUTH-01), `alerts` (`ALERT_RECIPIENTS_FILE`, see NOTIF), `msg91` (auth key file, templates), `allowed_email_domains` (list). Every secret has a `<NAME>_FILE` variant read from a Docker secret path. Support `.env` for dev only. `get_settings()` is `lru_cache`d. Startup validation lists all missing or invalid keys at once and exits non-zero. `.env.example` is generated from the model by `make env-example` | Missing `DATABASE_URL` stops the app with one message that names it. A `_FILE` value overrides the plain env value and is stripped of trailing newline. Settings repr never prints secrets (use `SecretStr`). Production env refuses `COOKIE_SECURE=false` and `ENCRYPTION_BACKEND` unset | none | M |
| BE-CORE-02 | `db.py`: engines, sessions, hooks | Async engine (`postgresql+psycopg://`) for the API, sync engine for Celery and CLI. Session isolation stays `READ COMMITTED` (required by the audit chain, see AUDIT). `get_session()` FastAPI dependency: yields an `AsyncSession`, **commits once after the endpoint returns without error, rolls back on any exception**, then runs post-commit callbacks. `sync_session()` context manager does the same for Celery tasks and the CLI. Hook registry on `session.info`: `register_pre_commit(db, fn)` (runs inside the transaction, just before `COMMIT`; an exception rolls everything back) and `register_post_commit(db, fn)` (runs after a successful commit; failures are logged and never raised). `independent_session()` opens a separate short transaction on its own connection that commits regardless of the caller's outcome (needed for failed-login counters and their audit rows). Per-session `SET LOCAL statement_timeout` (default 15 s, config) and `application_name` set to the service name | Service code never calls `commit()` (lint rule). A test shows pre-commit callbacks run before COMMIT and post-commit callbacks do not run after a rollback. `independent_session` rows survive when the outer request fails. Statement timeout is applied. Pool exhaustion returns `INTERNAL_ERROR`, not a hang | BE-CORE-01 | L |
| BE-CORE-03 | `clock.py` | `Clock` Protocol with `now() -> datetime` (UTC, tz-aware). `SystemClock` (uses `datetime.now(UTC)`), `FrozenClock(start)` with `advance(timedelta)` for tests. `get_clock()` dependency returns `SystemClock` unless overridden. Document the rule: decisions that must match the database (alert scan, overdue) use SQL `now()`, not this clock | `FrozenClock.advance` works. `SystemClock().now().tzinfo is UTC`. A naive datetime anywhere in the code base fails a ruff custom rule (ban `datetime.now()`, `datetime.utcnow()`, `datetime.today()`) | none | S |
| BE-CORE-04 | `time.py`: IST helpers | `IST = ZoneInfo("Asia/Kolkata")`. `to_ist(dt)`, `ist_date(dt) -> date`, `ist_day_range(d) -> (start_utc, end_utc)` (start inclusive, end exclusive, both tz-aware UTC), `ist_today(clock) -> date`, `parse_ist_time("HH:MM") -> time` (raises `ValueError` on bad input). `ensure_aware(dt)` raises `ValidationFailed` for naive values (used by Pydantic validators to reject naive timestamps) | Day boundary tests: `2026-12-01` IST range is `2026-11-30T18:30Z` to `2026-12-01T18:30Z`. 23:59 IST and 00:00 IST map to different IST dates. Naive input rejected. No DST handling needed (IST has none) but the code does not hard-code +05:30 | BE-CORE-03 | S |
| BE-CORE-05 | `errors.py` | `AppError(code, http_status, message, details=None, fields=None)`. Subclasses: `ValidationFailed` (422 `VALIDATION_ERROR`), `Unauthenticated` (401 `UNAUTHENTICATED`), `Forbidden` (403 `FORBIDDEN`), `NotFound` (404 `NOT_FOUND`), `Conflict` (409 `CONFLICT`), `InvalidState` (409 `INVALID_STATE`, carries `details={"status": ...}`). Every `code` value must be one of the codes in API-CONTRACT.md 1.2: enforce with a `StrEnum` `ErrorCode` and a unit test that compares the enum with the contract table (parsed from the markdown) | Unknown codes cannot be constructed. The contract test fails when a code is added to one side only. `str(error)` never includes `fields` values | none | S |
| BE-CORE-06 | `security.py` | `hash_password(plain) -> str` and `verify_password(hash, plain) -> bool` using `argon2-cffi` `PasswordHasher` with parameters from config (`ARGON2_TIME_COST`, `ARGON2_MEMORY_KIB`, `ARGON2_PARALLELISM`), `needs_rehash(hash)`, `dummy_verify()` (verifies against a fixed dummy hash to equalise timing when the user does not exist). `generate_token(nbytes=32) -> (raw, hash)` (URL-safe random, SHA-256 hex hash), `hash_token(raw)`, `constant_time_equals(a, b)` via `hmac.compare_digest`. `generate_temp_password()` (16 chars, from `secrets`, guaranteed to contain upper, lower, digit and symbol, no ambiguous characters) | Hash and verify round trip. A tampered hash returns `False`, never raises. `needs_rehash` is true after changing parameters. `generate_temp_password` output passes the AUTH password policy in 1000 random runs. Raw tokens are never logged | BE-CORE-01 | M |
| BE-CORE-07 | `crypto.py`: column encryption | Implements tech plan 6.2. `encrypt_text(db, plaintext) -> bytes` and `decrypt_text(db, ciphertext) -> str`. Ciphertext layout: 1 byte key version, then the encrypted payload, so the key can be rotated without a schema change (the tech plan mentions a `key_version` column; a prefix byte meets the interface text "key version stored with the value" and avoids a column on every encrypted table). Key ring loaded from `ENCRYPTION_KEYS_FILE` (`{"current": 2, "keys": {"1": "...", "2": "..."}}`). Backend `pgcrypto`: `pgp_sym_encrypt_bytea` and `pgp_sym_decrypt_bytea` with the key sent as a **bind parameter**. Backend `aesgcm` (the alternative from tech plan 6.2 and 19.6 item 3): AES-256-GCM in Python with a random 96-bit nonce, same `bytea` layout, selected by `ENCRYPTION_BACKEND`. `EncryptedText` SQLAlchemy `TypeDecorator` (`impl=LargeBinary`) using `bind_expression` and `column_expression` for `pgcrypto`, and `process_bind_param` and `process_result_value` for `aesgcm`, so models do not change when the backend changes. Provide `reencrypt_all` helper signature for key rotation (implemented as a CLI task later) | Round trip for both backends including unicode. Decrypt works for an older key version after rotation. Wrong key raises `DecryptionError` (never returns garbage). With `pgcrypto`, a test enables `log_statement=all` on a test DB and asserts the key does not appear in the server log (bind parameters only). Ciphertext of the same text differs between calls. `repr()` of a model never prints plaintext | BE-CORE-01, BE-CORE-02 | L |
| BE-CORE-08 | `events.py` | `publish_after_commit(db, event: str, payload: dict[str, str])` registers a post-commit callback that publishes JSON `{ "event": ..., "payload": ... }` to Redis channel `ivms:events`. Payload values must be UUID strings (validator rejects anything else, enforcing the IDs-only rule). Event names are validated against the list in API-CONTRACT.md Section 4. Publish failures are logged and counted (`events_publish_failures_total`) and never raise. `subscribe()` async generator (used by the ALERT SSE endpoint) yields parsed events and reconnects with backoff. Sync variant for Celery | A rolled-back transaction publishes nothing. A payload containing an email address is rejected. Redis down: the request still succeeds and the failure metric increments. `subscribe()` survives a Redis restart in a test | BE-CORE-02 | M |
| BE-CORE-09 | `pagination.py` | `encode_cursor(sort_values: Sequence[JsonScalar]) -> str` (URL-safe base64 of JSON, signed with an HMAC so users cannot craft cursors), `decode_cursor(str) -> list` (raises `ValidationFailed` on tampering), `Page[T]` generic model `{ items, next_cursor }`, helper `apply_cursor(query, sort_columns, cursor, limit)` for keyset pagination with a unique tiebreaker (`id`). `limit` clamped to the max in the contract (100, calendar 500) | Walk a 250-row dataset in pages of 100 with mixed sort directions: no duplicates, no gaps, even with identical sort values. Tampered cursor returns `VALIDATION_ERROR`. `next_cursor` is `null` on the last page | BE-CORE-05 | M |
| BE-CORE-10 | `logging.py` | `structlog` JSON renderer (timestamp ISO UTC, level, event, logger, request_id, user_id). `request_id` context var (set by APP middleware), `bind_user(user_id)`. **PII masking processor**: masks values by key (`password`, `token`, `authorization`, `cookie`, `phone`, `mobile`, `email`, `aadhaar`, `secret`, `key`) and masks by pattern in any string: Indian mobile (`(?:\+?91[\s-]?)?[6-9]\d{9}`), email, 12-digit Aadhaar-like numbers. Applies to the message and to nested dict and list values. Also redirect standard `logging` (uvicorn, sqlalchemy, celery) through the same processors. SQLAlchemy echo is off and bind parameters are never logged | Unit tests: each pattern masked, nested dict masked, masking does not change non-PII text. A test logs `"call 9876543210 or a@b.com"` and the output has neither. Overhead under 50 microseconds per line in a micro benchmark | BE-CORE-01 | M |
| BE-CORE-11 | `metrics.py` | Prometheus registry with multiprocess support (`PROMETHEUS_MULTIPROC_DIR`). Define every metric another module increments, so names stay stable: `alert_monitor_last_success_timestamp` (gauge, `livemostrecent`), `alert_trigger_to_sent_seconds` (histogram, buckets 5, 15, 30, 60, 120, 300), `notification_send_total{channel,status}`, `notification_outbox_pending_oldest_age_seconds`, `login_failures_total`, `account_lockouts_total`, `audit_chain_verify_last_success_timestamp`, `audit_chain_verify_failures_total`, `events_publish_failures_total`, `celery_task_duration_seconds{task}`, `celery_task_failures_total{task}`, `worker_heartbeat_timestamp`, `celery_queue_length{queue}`, `retention_last_purge_timestamp`, `export_requests_total{format}`. Rules: **no label may carry an ID, name, phone or email.** `setup_http_metrics(app)` wires `prometheus-fastapi-instrumentator` (route templates only). `metrics_asgi_app()` for `/metrics` | `/metrics` output lists every metric name above after one request. A label-lint unit test fails if any metric defines a label outside an allow-list (`channel`, `status`, `queue`, `task`, `format`, `method`, `handler`) | BE-CORE-01 | S |
| BE-CORE-12 | `deps.py`: auth dependency shim | Re-export `get_current_user`, `require_role(*roles)`, `require_csrf` so routers import from one place. To avoid an import cycle (AUTH imports CORE), implement as thin functions that import `app.auth.deps` lazily on first call, with `typing.TYPE_CHECKING` imports for type hints. Provide `CurrentUser` and `Actor` type aliases (`Actor = (user_id, role)` dataclass shared with AUDIT) | Importing `app.core.deps` does not import `app.auth` at module load (import-linter contract passes). Routers get correct typing. `require_role("ta")` on a security session gives `FORBIDDEN` | BE-CORE-05, BE-AUTH-06 | S |
| BE-CORE-13 | `ids.py` and `base.py` | `new_id() -> UUID` (UUIDv4, non-guessable, see 12). SQLAlchemy `DeclarativeBase` with the naming convention shared with MIG (`ix`, `uq`, `ck`, `fk`, `pk`), `TimestampMixin` (`created_at`, `updated_at` with server defaults `now()`), `BaseRepository` holding `db` and offering `get(id)`, `get_for_update(id)` (`with_for_update()`), `add(obj)`. A `BaseService` is **not** created (services are plain functions) | Naming convention appears in a generated DDL test. `get_for_update` emits `FOR UPDATE`. IDs are unique over 1e6 generations | BE-CORE-02 | S |
| BE-CORE-14 | Test support exports | Small helpers consumed by TEST module: `override_settings(**kw)`, `make_test_engine(url)`, `freeze(clock)` fixture factory. No production code imports them | TEST module fixtures import these and no copy-paste of engine setup exists elsewhere | BE-CORE-02, BE-CORE-03 | S |

## 7. Interfaces

Exactly as in BE/MODULE-INTERFACES.md, CORE table: `core.config.get_settings()`, `core.db.get_session()` and `sync_session()`, `core.clock.Clock`, `core.time` (`IST`, `to_ist`, `ist_date`, `ist_day_range`, `ist_today`, `parse_ist_time`), `core.errors`, `core.security`, `core.crypto`, `core.events.publish_after_commit`, `core.pagination`, `core.logging`, `core.metrics`, `core.deps`.

Additions made by this spec (for the interfaces file, see section 12):

| Name | Meaning |
|---|---|
| `core.db.register_pre_commit(db, fn)` | Run `fn(db)` inside the transaction just before COMMIT. Used by AUDIT to flush queued audit rows last |
| `core.db.register_post_commit(db, fn)` | Run `fn()` after a successful COMMIT. Used by events and by `worker.dispatch.enqueue_after_commit` |
| `core.db.independent_session()` | Own transaction that commits regardless of the caller. Used by AUTH for failed-login counters |
| `core.ids.new_id()` | UUID factory |
| `core.base.Base`, `TimestampMixin`, `BaseRepository` | SQLAlchemy base and repository helper |

## 8. Rules, validation and edge cases

- **Transactions**: one transaction per request. Services never commit. The dependency commits after the endpoint returns and rolls back on any exception, including `AppError`. Anything that must survive an error (failed login counter) uses `independent_session()` explicitly.
- **Isolation**: `READ COMMITTED` everywhere. The audit hash chain relies on a fresh snapshot per statement.
- **Time**: UTC in storage and in logs. IST only through `core.time`. Naive datetimes are a bug and raise.
- **IDs-only**: events and Celery arguments carry UUID strings only. Both validators reject other value shapes.
- **Secrets**: only from files or environment, never logged, never part of an exception message.
- **Encryption**: the key is a bind parameter, never interpolated into SQL text. Keys rotate by adding a new version and re-encrypting in the background. Old versions stay in the key ring until nothing uses them.
- **Pagination**: cursors are signed. A cursor from a different endpoint or sort order is rejected.
- **Edge cases**: Redis unavailable at startup (API starts, `/readyz` is 503); decrypt of a NULL column returns `None`; empty string plaintext is stored encrypted (not NULL).

## 9. Security, privacy and audit

- PII (phone, email, Aadhaar last 4) is encrypted through `EncryptedText` only. Masking in logs is defence in depth, not the primary control.
- `log_statement = 'none'` and parameter-free slow query logs are DevOps settings, but CORE tests verify the key never appears in server logs (BE-CORE-07).
- No audit rows are written by CORE. `core.deps.Actor` is the type AUDIT consumes.
- Cursor signing key and CSRF secret come from Docker secrets.

## 10. Testing requirements

- Unit: config validation and `_FILE` precedence, clock, IST day ranges (boundaries around midnight IST), error enum versus contract, Argon2 helpers and temp password generator, token helpers, cursor signing and tampering, log masking patterns, metric label allow-list.
- Integration (testcontainers, real Postgres 16 and Redis 7): session commit and rollback semantics, pre and post commit hooks, `independent_session`, encryption round trip for both backends including rotation, `log_statement=all` key-leak check, events publish and subscribe, keyset pagination across 250 rows.
- Property test: `ist_day_range` covers exactly 24 hours and consecutive days tile with no gap.
- Lint: custom ruff rules banning `datetime.now()`, `utcnow()`, and `session.commit()` outside CORE.

## 11. Definition of Done

- [ ] All items in the Global Definition of Done in BE/SPEC.md Section 7.
- [ ] Every item in the CORE table of the interfaces file exists with the documented signature.
- [ ] Banned-call lint rules active in CI.
- [ ] Log masking proven by test, including SQLAlchemy and Celery loggers.
- [ ] Encryption key never appears in any log in the integration test.
- [ ] Metric label allow-list test passes.

## 12. Open items and assumptions

- **Interface gap (needs the interfaces file updated):** hooks `register_pre_commit`, `register_post_commit`, `independent_session`, `core.ids.new_id` and `core.base` are used by AUDIT, AUTH, WORKER and events but are not listed in the CORE table of MODULE-INTERFACES.md. Add them.
- **Interface gap:** `core.deps` re-exports AUTH functions while AUTH imports CORE. This spec resolves the cycle with lazy imports (BE-CORE-12). Alternative: define `require_role` and `require_csrf` in AUTH only and have routers import from `app.auth.deps`. Decide once and update both files.
- **Tech plan vs interfaces:** plan 6.2 says a `key_version` column; the interfaces file says "key version stored with the value". This spec uses a prefix byte. Confirm.
- Assumption: UUIDv4 for IDs (tech plan 5.4 allows v4 or v7). v7 would reveal creation time in the ID.
- Assumption: `ENCRYPTION_BACKEND` default is `pgcrypto` (decision log). Whether InfoSec prefers app-layer AES-GCM is open (tech plan 19.6 item 3). Both are built so the decision does not block.
- Assumption: statement timeout 15 s, pool size 10 per API worker. Tune during load test (Phase 6).
