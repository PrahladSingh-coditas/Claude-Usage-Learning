# Tech Stack and Implementation Plan

## Interview Scheduling and Visitor Management System

| Item | Detail |
|---|---|
| Source document | [BRD.md](BRD.md) v1.0 (Draft) |
| Document version | 1.0 (Draft) |
| Date | 2026-12-01 |
| Audience | Engineering team, IT / InfoSec, TA and Security leads (for the decisions in Sections 2 and 19) |
| Status | Proposed. Pending review of the open decisions in Section 19 |

---

## 1. Overview and Design Principles

The system is an internal, single-office, IST-only web application used by two teams: **TA** (schedules interviews) and **Security** (checks interviewees in and out and responds to missed-checkout alerts). Interviewees never touch the system. See the BRD for the full requirements.

The design follows these principles. Each one comes from a BRD requirement.

1. **Alerts must not fail silently.** The 1-minute alert target, failed-send logging, and the "no untracked departures" objective drive the architecture: a database-backed alert state machine, an outbox for sends, and monitoring of the monitor itself (Section 7 and Section 13).
2. **The database is the source of truth for time and state.** The server clock (DB `now()`) decides check-in rules, overdue status and alert triggers. Clients never send timestamps for check-in or check-out.
3. **Least data, strongest controls.** Only the Aadhaar last 4 digits are stored. Sensitive columns are encrypted. Aadhaar is masked in every response. PII is purged after 1 year (DPDP Act, 2023).
4. **Accountability by construction.** Every state-changing action writes a tamper-evident audit entry in the same transaction.
5. **Boring, operable infrastructure.** One Linux VM, Docker Compose, Postgres and Redis, and a self-hosted monitoring stack. No Kubernetes and no public exposure.
6. **Gate-desk usability.** Check-in and check-out take a few taps on a phone, tablet or PC.

---

## 2. Decision Log (answers gathered for this plan)

| Area | Decision | Notes |
|---|---|---|
| Backend | Python 3.12 + FastAPI | |
| Frontend | React + Vite + TypeScript | Tailwind CSS + shadcn/ui |
| Database | PostgreSQL 16 | + `pgcrypto` |
| Hosting | On-premises Linux VM | Docker Compose |
| TLS | Nginx + certificate from the company's internal CA | |
| Network | Office LAN/Wi-Fi + VPN only | Not exposed to the internet (outbound access for MSG91 and SMTP is required, see 12.6) |
| Alert channels | **MSG91 WhatsApp primary, MSG91 SMS fallback** | Single vendor, behind a provider-adapter interface |
| Email | Company SMTP / Exchange / Workspace relay | |
| Real-time UI | Server-Sent Events (SSE) | |
| Scheduler | Celery beat + Celery worker + Redis | 30-second tick |
| Sessions | Server-side session in an HttpOnly cookie + CSRF protection | Revocable immediately |
| Password policy | Min 10 chars, Argon2id, common-password check, lockout after 5 failures, no forced expiry | Resolves BRD open item #5 |
| TA signup | Allow-listed domain + email verification + **approval by an existing TA** | Resolves open item #6. **This amends BR-16**, see 19.1 |
| Retention | Nightly hard-delete of interviewee PII older than 365 days | Audit log keeps non-PII metadata only |
| Data at rest | LUKS full-disk + `pgcrypto` column encryption + encrypted nightly `pg_dump` | |
| Audit log | Append-only, DB-enforced, hash-chained | |
| Reports | CSV + XLSX + server-generated PDF + print stylesheet | |
| Testing | pytest, Vitest, Playwright E2E, ruff, mypy, ESLint | |
| CI/CD | GitLab CI + GitLab container registry | |
| Observability | JSON logs, Prometheus, Grafana, Loki, Alertmanager | |
| Overnight alerts | Stop repeating after max repeats / office-close time, then flag **Unresolved** | Resolves open item #11. Defaults in 7.6 |
| Same-day reschedule after check-in | Blocked. Only a duration extension is allowed (BR-22) | Resolves open item #10 |
| Late tolerance | Configurable, **default 0 min** (any time after expected arrival is "Late") | Assumed. Open item #13 |
| Early-departure flag | None. Only "Early by X min" is displayed (BR-26) | Assumed. Open item #9 |

---

## 3. Stack Summary

Pin exact versions in lock files at project kickoff. The majors below are the intended baseline.

| Layer | Technology | Why |
|---|---|---|
| Language (backend) | Python 3.12 | Team choice. Typed, mature ecosystem |
| API framework | FastAPI + Uvicorn (under Gunicorn) | Async, OpenAPI, Pydantic validation |
| Validation / schemas | Pydantic v2 | Strict request and response models |
| ORM / migrations | SQLAlchemy 2.0 + Alembic + psycopg 3 | Async engine in the API. Sync engine in Celery tasks |
| Background jobs | Celery 5 + Celery beat | Alert monitor, notifications, purge, audit verifier |
| Broker / pub-sub | Redis 7 | Celery broker, SSE fan-out |
| Database | PostgreSQL 16 + `pgcrypto`, `citext` | Relational integrity, row locking, triggers |
| Auth | Server-side sessions, `argon2-cffi`, `zxcvbn` | See Section 8 |
| HTTP client | `httpx` + `tenacity` | MSG91 calls with retries |
| Email | `aiosmtplib` / `smtplib` to the company relay | Verification and reset mails |
| Reports | `XlsxWriter` / `openpyxl` (XLSX), `csv` (CSV), WeasyPrint (PDF) | Streaming exports, PDF of the daily log |
| Logging / metrics | `structlog`, `prometheus-fastapi-instrumentator`, `prometheus_client` | JSON logs and metrics |
| Rate limiting | Nginx `limit_req` + `slowapi` | Defence in depth on auth endpoints |
| Frontend | React 19 (or 18 LTS) + Vite + TypeScript (strict) | SPA served as static files |
| UI | Tailwind CSS + shadcn/ui (Radix) | Accessible, touch-friendly, small bundle |
| Data fetching | TanStack Query | Caching, refetch on SSE events |
| Forms | React Hook Form + Zod | Shared validation shapes |
| Dates | `date-fns` + `date-fns-tz` (Asia/Kolkata) | IST display |
| Routing | React Router | Role-guarded routes |
| Web server | Nginx | TLS, static assets, reverse proxy, SSE |
| Containers | Docker + Docker Compose | Single-VM deployment |
| Monitoring | Prometheus, Grafana, Loki + Promtail, Alertmanager, node_exporter, cAdvisor, postgres_exporter, redis_exporter | Self-hosted |
| Notifications | MSG91 (WhatsApp + SMS) | Behind `NotificationProvider` interface |
| CI/CD | GitLab CI, GitLab Container Registry | |
| Quality | ruff, mypy, pytest, testcontainers, freezegun, Vitest, React Testing Library, Playwright, axe, ESLint, Prettier | |
| Security scanning | pip-audit, bandit, npm audit, Trivy, gitleaks | In CI |
| Backup | `pg_dump` (custom format) + `age` encryption + off-host copy | Optional upgrade: pgBackRest for point-in-time recovery |

---

## 4. Architecture

### 4.1 Component diagram

```
                          Office LAN / Wi-Fi / VPN
        ┌────────────────────────────────────────────────────────┐
        │  Browsers: TA (desktop)    Security (PC / tablet / phone) │
        └───────────────────────────┬────────────────────────────┘
                                    │ HTTPS (internal-CA cert)
                          ┌─────────▼──────────┐
                          │       Nginx         │  static SPA, TLS, headers,
                          │  (reverse proxy)    │  rate limits, SSE passthrough
                          └───┬────────────┬────┘
                    /api/*    │            │  /  (static React build)
                   ┌──────────▼───┐        │
                   │   FastAPI    │        │
                   │ (Gunicorn +  │◄───────┘ (same origin, no CORS)
                   │  Uvicorn)    │
                   └──┬────────┬──┘
        SQL (app_rw)  │        │ pub/sub, sessions rate-limit
                ┌─────▼───┐  ┌─▼───────┐        ┌────────────────────┐
                │Postgres │  │  Redis  │◄───────┤ Celery worker(s)   │
                │ 16      │◄─┼─────────┼────────┤ Celery beat (x1)   │
                └─────────┘  └─────────┘        └─────┬──────────────┘
                                                      │ outbound HTTPS / SMTP
                                          ┌───────────▼────────────┐
                                          │ MSG91 (WhatsApp, SMS)  │
                                          │ Company SMTP relay     │
                                          └────────────────────────┘

   Observability sidecars: Prometheus, Grafana, Loki/Promtail, Alertmanager, exporters
```

### 4.2 Containers (Docker Compose)

| Service | Image / source | Notes |
|---|---|---|
| `nginx` | nginx + built SPA assets (multi-stage image) | Only service with published ports (443, 80 redirect) |
| `api` | `backend/Dockerfile` | Gunicorn with 2 to 4 Uvicorn workers. Runs Alembic on deploy via a one-shot `migrate` service |
| `worker` | same image as `api` | `celery -A app.worker worker -Q default,notifications` |
| `beat` | same image as `api` | `celery beat`. **Exactly one instance** |
| `postgres` | `postgres:16` | Volume on the LUKS-encrypted disk. Not published |
| `redis` | `redis:7` | Password-protected, internal network only |
| `prometheus`, `grafana`, `loki`, `promtail`, `alertmanager` | official images | Internal network. Grafana exposed through Nginx on a sub-path or sub-domain |
| exporters | node_exporter, cAdvisor, postgres_exporter, redis_exporter | |

### 4.3 Typical request flow

1. The browser calls `https://interviews.<company-internal>/api/v1/...` with the session cookie and an `X-CSRF-Token` header (for unsafe methods).
2. Nginx forwards to `api`. FastAPI loads the session, checks the role (RBAC dependency) and validates the body with Pydantic.
3. A service-layer function opens a transaction, takes row locks where needed, applies the state-machine rules, writes the business rows **and** the audit row, and commits.
4. After commit, the API publishes a small event (IDs only) to Redis. Open Security screens receive it over SSE and refetch.

### 4.4 Alert flow (summary, details in Section 7)

```
beat (every 30s) ─► scan_overdue ─► alert row (open) ─► outbox rows ─► send_notification task
                                          │                              │ WhatsApp → (fail / not delivered) → SMS
                                          └─► Redis pub/sub ─► SSE ─► Security screen banner
Security: acknowledge / remarks / check-out ─► alert cleared, pending sends cancelled
```

---

## 5. Backend Design

### 5.1 Module layout

```
backend/
  app/
    main.py                # FastAPI app factory, middleware, routers
    core/                  # config (pydantic-settings), db, security, time (IST helpers), logging, metrics
    auth/                  # login/logout, sessions, CSRF, password policy, reset, email verification
    users/                 # TA signup, TA approval, Security accounts, deactivate/reactivate
    appointments/          # CRUD, reschedule, cancel, duration extension, state machine
    visits/                # check-in, check-out, corrections, delay/variance calculation, "currently inside"
    alerts/                # monitor logic, alert state machine, acknowledge/remarks, SSE endpoint
    notifications/         # outbox, provider adapters (msg91_whatsapp, msg91_sms, log/mock), email
    reports/               # daily log, CSV/XLSX streaming, PDF rendering
    audit/                 # hash-chained writer, verifier
    retention/             # purge job
    settings/              # app_settings read/update
    cli.py                 # create-first-ta, unlock-user, verify-audit, etc.
    worker.py              # Celery app + beat schedule
  migrations/              # Alembic
  tests/
```

Each module follows a **router → service → repository** layering. Routers handle HTTP only. Services hold business rules and transactions. Repositories hold queries. No business logic lives in routers or in the frontend.

### 5.2 Appointment state machine (BRD 4.6)

```
Scheduled ──check-in──► Checked-in ──(now ≥ expected_departure + grace)──► Pending Checkout
    │                       │                                                   │
 cancel (TA, reason)     check-out                                         check-out
    ▼                       ▼                                                   ▼
Cancelled              Completed ◄──────────────────────────────────────────────┘
```

- Transitions are implemented in one service module (`appointments/state.py`) and enforced again in the database with CHECK constraints (for example `status = 'completed'` requires an actual departure).
- `Pending Checkout` is set by the alert monitor. It is not set by user actions.
- **Duration extension** (BR-22) is allowed after check-in and only increases the duration. It recalculates expected departure and the alert trigger time. If the new trigger time is in the future, a `Pending Checkout` appointment returns to `Checked-in` and its open alert is closed with reason `extended`. Confirm this behaviour in 19.3.
- Concurrency: every transition does `SELECT ... FOR UPDATE` on the appointment row, and `visits.appointment_id` is `UNIQUE`. Two Security users cannot double check-in.

### 5.3 Time handling

- All timestamps are stored as `timestamptz` in UTC and displayed in `Asia/Kolkata`.
- "Appointment date" is the IST calendar date of `interview_at`. Queries for "today" use explicit IST day-boundary ranges (`>= day_start AND < day_end`) so indexes are used.
- Check-in rule (BR-09): allowed only when the IST date of `now()` equals the appointment's IST date. Early same-day arrival is allowed.
- **Server time only.** Check-in and check-out store the server timestamp. Any other value goes through the correction flow (BR-28) with a mandatory reason.
- Delay (BR-10) is derived on read: `actual_arrival - expected_arrival` compared with `late_tolerance_min` (default 0). Output is `On time`, `Late by X min` or `Early by X min`. Departure variance (BR-26) is the same, against expected departure. Derived values are not stored, so corrections can never leave them inconsistent.
- The host runs NTP (`chrony`). Clock drift directly affects alert accuracy (Section 12.7).

### 5.4 Key libraries and conventions

- Settings via `pydantic-settings`. Secrets are read from Docker secrets files, never from the image.
- Errors use a single JSON envelope: `{ "error": { "code": "...", "message": "...", "fields": {...} } }`.
- OpenAPI/Swagger UI is enabled in dev and disabled in production.
- IDs are UUIDv7 or UUIDv4 (non-guessable). Pagination is cursor-based for lists that can grow.
- Celery tasks carry **IDs only**, never PII, because Redis is not encrypted at rest.

---

## 6. Data Model

PostgreSQL 16. `citext` for case-insensitive usernames. Column types are indicative. Final DDL lives in Alembic migrations.

### 6.1 Tables

**`users`**

| Column | Notes |
|---|---|
| `id` uuid PK | |
| `full_name` text | |
| `username` citext UNIQUE | |
| `email` citext UNIQUE NULL | Mandatory for TA (CHECK by role). Optional for Security |
| `mobile` text NULL | |
| `password_hash` text | Argon2id |
| `role` enum(`ta`,`security`) | |
| `status` enum(`pending_verification`,`pending_approval`,`active`,`inactive`,`rejected`) | BRD "Active/Inactive" plus the signup states |
| `failed_logins`, `locked_until` | Lockout |
| `must_change_password` bool | For TA-issued temporary passwords |
| `approved_by`, `approved_at`, `created_by`, `created_at` | |

**`sessions`**: `id` (random 256-bit, stored hashed), `user_id`, `csrf_token_hash`, `created_at`, `last_seen_at`, `expires_at`, `ip`, `user_agent`, `revoked_at`. Deactivating a user revokes all of their sessions in the same transaction.

**`email_verification_tokens`** / **`password_reset_tokens`**: `token_hash`, `user_id`, `expires_at`, `used_at`. Single-use, short-lived (24 h for verification, 30 min for reset).

**`appointments`**

| Column | Notes |
|---|---|
| `id` uuid PK | |
| `interviewer_name`, `interviewer_emp_id` | Mandatory |
| `interviewer_dept`, `interviewer_email`, `interviewer_phone` | Optional |
| `interviewee_name` | Plaintext (needed for search and sorting) |
| `interviewee_phone_enc`, `interviewee_email_enc`, `aadhaar_last4_enc` | `bytea`, encrypted with `pgcrypto` |
| `position` | |
| `interview_at` timestamptz | Date and time of the interview |
| `expected_arrival_at` timestamptz | |
| `duration_min` int CHECK > 0 | |
| `expected_departure_at` timestamptz | Set by the service. `CHECK (expected_departure_at = interview_at + duration_min * interval '1 minute')` |
| `status` enum | `scheduled`, `checked_in`, `pending_checkout`, `completed`, `cancelled` |
| `cancel_reason` | CHECK: required when cancelled |
| `created_by`, `created_at`, `updated_at` | |

Indexes: `(interview_at)`, `(status, interview_at)`.

**`appointment_schedule_history`** (BR-20): `appointment_id`, `previous_interview_at`, `previous_expected_arrival_at`, `previous_duration_min`, `changed_by`, `changed_at`, `reason`.

**`visits`** (one row per checked-in appointment)

| Column | Notes |
|---|---|
| `appointment_id` PK/FK UNIQUE | |
| `actual_arrival_at`, `arrival_recorded_by` | |
| `actual_departure_at` NULL, `departure_recorded_by` | CHECK `actual_departure_at >= actual_arrival_at` |

Partial index for the monitor: `CREATE INDEX ON visits (appointment_id) WHERE actual_departure_at IS NULL`.

**`time_corrections`** (BR-28): `visit_id`, `field` (`arrival`/`departure`), `old_value`, `new_value`, `reason` (NOT NULL), `corrected_by`, `corrected_at`.

**`alerts`**

| Column | Notes |
|---|---|
| `id`, `appointment_id` | |
| `state` | `open`, `acknowledged`, `cleared`, `unresolved` |
| `first_raised_at`, `last_sent_at`, `next_due_at`, `repeat_count` | |
| `acknowledged_by`, `acknowledged_at`, `remarks` | |
| `cleared_at`, `clear_reason` | `checked_out`, `extended`, `cancelled` |

Partial UNIQUE index: only one non-cleared alert per appointment.

**`notification_deliveries`** (outbox): `id`, `alert_id`, `channel` (`inapp`/`whatsapp`/`sms`), `recipient_ref` (index into the configured recipient list, not the number), `status` (`pending`, `sent`, `delivered`, `failed`, `cancelled`), `provider_message_id`, `attempts`, `last_error`, `created_at`, `sent_at`, `delivered_at`. Failed sends stay visible to Security and TA (NFR: failed sends must be logged and visible).

**`audit_log`**: see Section 9.

**`app_settings`**: key/value with type and audit. See 7.6 for keys.

### 6.2 Column encryption (pgcrypto)

- Encrypted: interviewee phone, interviewee email, Aadhaar last 4. Name stays plaintext so Security can search it. Everything is also protected by LUKS and role-based access.
- Implementation: a SQLAlchemy `TypeDecorator` wraps values with `pgp_sym_encrypt(value, key)` on write and `pgp_sym_decrypt(col, key)` on read. The key comes from a Docker secret and is never stored in the database. A `key_version` column is added so the key can be rotated.
- **Caveat.** With `pgcrypto`, the key travels to the database in each statement. Mitigations: bind parameters only, `log_statement = 'none'`, `log_min_duration_statement` without parameters, no `pg_stat_statements` parameter capture, and a local Unix socket or an internal-only network. If InfoSec prefers that the key never reaches Postgres, the alternative is app-layer AES-256-GCM into the same `bytea` columns. The table design does not change. See 19.6.
- **Phone search (BR-25).** Encrypted columns cannot be searched in SQL. Security search runs over **today's** appointments (a small set). The API decrypts that set and filters by name or phone in memory. No cross-date phone search is offered to Security. TA searches by name, position, interviewer and date.
- Aadhaar masking (BR / Privacy): the API serializer always emits `XXXX-XXXX-1234`. There is no code path that returns the raw 4 digits except the Security check-in verification view, which shows only the last 4 and is audited.

---

## 7. Alert Engine

### 7.1 Monitor

- `beat` triggers `scan_overdue` every **30 seconds** (target: fire within 60 s of the trigger time, per NFR).
- `scan_overdue` runs on the **database clock**:

```sql
SELECT a.id
FROM appointments a
JOIN visits v ON v.appointment_id = a.id
LEFT JOIN alerts al ON al.appointment_id = a.id AND al.state IN ('open','acknowledged')
WHERE a.status IN ('checked_in','pending_checkout')
  AND v.actual_departure_at IS NULL
  AND now() >= a.expected_departure_at + make_interval(mins => :grace)
  AND (al.id IS NULL OR now() >= al.next_due_at)
FOR UPDATE OF a SKIP LOCKED;
```

- For each row: set status to `pending_checkout`, create the alert (first time) or increment `repeat_count`, set `next_due_at = now() + repeat_interval`, create outbox rows, and publish to Redis. All in one transaction. The scan is idempotent. If a tick is missed, the next tick catches up.
- No alerts for no-shows, cancelled appointments or completed visits (BR-32). The query only sees checked-in visits without a departure.

### 7.2 Delivery (WhatsApp, then SMS fallback)

1. One outbox row is created per configured recipient. The `send_notification` task sends the **WhatsApp template message** through the MSG91 adapter.
2. If the API call fails, or MSG91 reports the message is not delivered within **N seconds** (default 45), the task sends the **SMS** instead and marks the WhatsApp row `failed`.
3. Retries use `tenacity` with exponential backoff (max 3 attempts per channel).
4. Delivery status is **polled** from MSG91 (outbound only). It is not received by webhook, because the application is LAN/VPN-only and the provider cannot reach it. If InfoSec later allows a locked-down inbound webhook (IP allow-list + HMAC), the adapter can switch to it. See 19.4.
5. Message content (BRD section 8): interviewee name, phone, interviewer name, expected departure time, minutes overdue. Message bodies are rendered from pre-approved templates with variables.

**Provider interface**

```python
class NotificationProvider(Protocol):
    async def send(self, to: str, template: str, variables: dict) -> SendResult: ...
    async def status(self, provider_message_id: str) -> DeliveryStatus: ...
```

Implementations: `Msg91WhatsApp`, `Msg91Sms`, and `LogProvider` (dev/test, writes to logs). Provider selection is by configuration, so a vendor change does not touch alert logic.

### 7.3 In-app alerts (SSE)

- Endpoint `GET /api/v1/stream/alerts` (Security role). Cookie-authenticated, same origin. Response is `text/event-stream` with a 15-second heartbeat comment.
- The API subscribes to a Redis channel. Events carry **IDs only** (`alert.raised`, `alert.updated`, `alert.cleared`). The client then refetches over the normal authenticated API, so PII never rides the pub/sub channel.
- Reconnect: the browser `EventSource` reconnects automatically. On every (re)connect the client refetches the active-alerts list, because the database, not the stream, is the source of truth. If SSE is down for more than 30 s, the client falls back to polling every 15 s.
- Nginx: `proxy_buffering off; proxy_read_timeout 1h;` for the stream location (Section 12.3).

### 7.4 Security actions (BR-14, BR-31)

| Action | Effect |
|---|---|
| Acknowledge | `state = acknowledged`, `acknowledged_by/at` logged, audit entry. Repeats **continue** until check-out (BR-30) |
| Add remarks | Stored on the alert, audit entry |
| Record departure | Visit completed, alert `cleared`, pending outbox rows set `cancelled`, audit entry |

### 7.5 Duration extension by TA

Recalculates `expected_departure_at` and the alert trigger. See 5.2 for the status rules. Audited.

### 7.6 Overnight and runaway alerts (open item #11)

| Setting | Default (assumed) | Effect |
|---|---|---|
| `alert_grace_min` | 15 | BRD default |
| `alert_repeat_min` | 15 | BRD default |
| `alert_max_repeats` | 8 | After this many repeats the alert becomes `unresolved` |
| `office_close_time` | 21:00 IST (to be confirmed) | Repeats stop at or after this time, alert becomes `unresolved` |
| `late_tolerance_min` | 0 | Open item #13 |
| `delivery_fallback_seconds` | 45 | WhatsApp to SMS fallback |

An `unresolved` alert stays visible with a red "Unresolved" badge on the Security screen and in the next morning's list until a departure is recorded or Security records a remark and acknowledges. It never silently disappears. Recipient numbers are **not** in `app_settings`. They are deployment configuration (Docker secret/env), as per BRD section 8.

### 7.7 Self-monitoring (dead-man's switch)

The beat/worker emits a `alert_monitor_last_success_timestamp` metric on every successful scan. Prometheus alerts IT if the metric is stale for more than 90 seconds, if the outbox has `pending` rows older than 2 minutes, or if the MSG91 failure rate rises. This closes the risk of "the monitor is down and nobody knows".

---

## 8. Authentication, Authorisation and Security

### 8.1 Sessions and CSRF

- Login with username and password creates a server-side session. The cookie is `HttpOnly; Secure; SameSite=Lax; Path=/`. Only a random session ID is in the cookie, and only its hash is stored in the database.
- CSRF: a per-session token is returned from `/auth/me` and sent in `X-CSRF-Token` on every POST/PUT/PATCH/DELETE. Same-origin deployment means no CORS configuration is needed, and none is enabled.
- Session lifetime (assumed, confirm in 19.5): TA idle timeout 60 minutes, absolute 12 hours. Security absolute 12 hours (one shift) with a long idle limit so the alert screen is not logged out at the gate desk.
- Deactivating a user (BR-17) revokes sessions immediately.

### 8.2 Passwords

- Argon2id (`argon2-cffi`) with parameters tuned to about 100 to 250 ms on the target VM.
- Minimum 10 characters, rejection of common and breached passwords using `zxcvbn` plus a bundled offline top-passwords list. HaveIBeenPwned is not used because the server has restricted outbound access.
- Lockout: 5 consecutive failures lock the account for 15 minutes (counted per username). TA can unlock Security accounts. Nginx `limit_req` on `/auth/*` limits per-IP abuse.
- No forced periodic expiry (NIST SP 800-63B). Change on suspected compromise and on first login after a TA-issued temporary password.

### 8.3 Account lifecycle

| Flow | Steps |
|---|---|
| **TA self-signup** (BR-16, amended) | Sign up with email on an allow-listed domain → verification email → `pending_approval` → an existing, different TA approves or rejects → `active`. Approvers are notified by email |
| **First TA** | Created by CLI (`python -m app.cli create-first-ta`) during installation |
| **Security accounts** (BR-17) | Created, deactivated and reactivated by TA. Security cannot self-register |
| **Password reset** (BR-18) | Users with an email: self-service reset link. **Security users without an email**: a TA issues a one-time temporary password (`must_change_password`). Both are audited. See 19.5 |

### 8.4 Authorisation matrix

| Capability | TA | Security |
|---|:-:|:-:|
| Create / edit / reschedule / cancel appointments (before check-in) | ✔ | |
| Extend duration after check-in | ✔ | |
| View all appointments and read-only visit status (BR-23, BR-24) | ✔ | |
| Today's list, search, currently inside, check-in, check-out | | ✔ |
| Correct actual arrival / departure (BR-28) | | ✔ |
| View alerts, acknowledge, remarks | | ✔ (TA read-only) |
| Manage Security users, approve TA signups | ✔ | |
| Daily log view/print, CSV/XLSX/PDF export | ✔ | ✔ |
| Edit alert/late settings | ✔ | |

Enforced by a `require_role(...)` FastAPI dependency on every router, plus tests that call every endpoint with each role.

### 8.5 Hardening checklist

- Nginx security headers: `Strict-Transport-Security`, `Content-Security-Policy` (self only, no inline scripts), `X-Content-Type-Options`, `Referrer-Policy: same-origin`, `X-Frame-Options: DENY`, `Permissions-Policy`.
- TLS 1.2+ (prefer 1.3) with certificates from the internal CA. Redirect HTTP to HTTPS.
- Input validation through Pydantic. Output encoding by React. Parameterised SQL only.
- **CSV/XLSX injection**: cells starting with `= + - @` are prefixed with `'` on export.
- Postgres: separate roles (Section 9.3), no superuser from the app, listening only on the internal Docker network.
- Redis: `requirepass`, internal network only, no PII in keys or values.
- Secrets: Docker secrets or a root-only env file, outside the repo. `gitleaks` in CI.
- Host: LUKS on the data disk, SSH keys only, firewall allowing 443 from LAN/VPN only, unattended security updates, outbound allow-list for MSG91 and the SMTP relay.
- Dependency and image scanning in CI (Section 15).

### 8.6 DPDP Act, 2023 mapping

| Principle | How the design addresses it |
|---|---|
| Data minimisation | Aadhaar last 4 only, no scans, no full number, no walk-ins, no extra visitor data |
| Purpose limitation | Data used only for interview scheduling and premises access control |
| Storage limitation | Hard purge after 365 days (Section 10) |
| Security safeguards | TLS, LUKS, column encryption, RBAC, audit, session controls |
| Accountability | Immutable audit log, access to PII exports is logged |
| Breach readiness | Centralised logs, audit chain, runbook (to be written with InfoSec) |

Legal/InfoSec sign-off on this mapping is open item #7 and is tracked in 19.

---

## 9. Audit Log

### 9.1 What is logged (BR-35)

Create, edit, reschedule, cancel, check-in, check-out, time correction, alert raised, acknowledgement, remark, alert cleared, account create/approve/reject/deactivate/reactivate, password reset, login success/failure/lockout, export, settings change, purge run.

### 9.2 Structure

| Column | Notes |
|---|---|
| `id` bigserial | Monotonic |
| `occurred_at` timestamptz | DB `now()` |
| `actor_user_id`, `actor_role` | NULL for system actions |
| `action` | e.g. `appointment.cancel` |
| `entity_type`, `entity_id` | Plain UUID with **no foreign key**, so it survives purge |
| `data` jsonb | Non-PII details only (old and new times, status, reason codes) |
| `prev_hash`, `row_hash` | `row_hash = sha256(prev_hash ‖ canonical_json(row))` |

Free-text reasons and remarks (BR-21, BR-28, BR-14) can contain personal data. The UI shows a warning ("do not enter personal details"). Audit rows copy the reason text, so the purge job also redacts `data.reason`/`data.remarks` for entries tied to purged appointments, if InfoSec decides they are personal data. See 19.6.

### 9.3 Immutability and DB roles

| Role | Rights |
|---|---|
| `app_rw` | Normal tables read/write. On `audit_log` **INSERT and SELECT only** |
| `purge_role` | DELETE on appointments, visits, alerts, notification_deliveries, time_corrections, schedule history. **No rights on `audit_log` except INSERT** |
| `migrator` | DDL. Used only by the migrate job |
| `readonly_ops` | SELECT for monitoring/exporters |

- A `BEFORE UPDATE OR DELETE OR TRUNCATE` trigger on `audit_log` raises an exception for every role.
- Inserts go through one function that takes `pg_advisory_xact_lock(<audit key>)`, reads the previous hash and inserts the new row. Writes are serialised, which is acceptable at this volume (hundreds of events per day).
- A nightly `verify_audit_chain` Celery job recomputes the chain and alerts IT on any break. The same check is available through the CLI.

---

## 10. Retention and Purge (BR-36)

- Nightly (e.g. 02:00 IST) Celery task under `purge_role`: deletes appointments with `interview_at < now() - 365 days`. The `ON DELETE CASCADE` relations remove visits, alerts, deliveries, corrections and schedule history.
- A non-PII audit event (`retention.purge`, counts and date cut-off) is written. Earlier audit entries keep only IDs and non-PII metadata.
- Users (TA/Security) are not interviewee data and are not purged. Deactivated accounts are retained for accountability.
- **Backups.** A purge is not effective while old backups keep the data. Recommendation: keep **30 daily backups** and no long-term archives, so purged data ages out of backups within about 30 days. Legal must confirm this window (19.6). Backups are encrypted with `age`, copied to a second host, and a restore drill is run quarterly.
- A dry-run mode (`--dry-run`) reports what would be deleted. The first production run is manually approved.

---

## 11. Frontend Design

### 11.1 Routes and screens

| Area | Routes / screens |
|---|---|
| Public | `/login`, `/signup` (TA), `/verify-email`, `/forgot-password`, `/reset-password` |
| TA | `/appointments` (list with filters by date, status, name, interviewer, plus a day/week calendar view), `/appointments/new`, `/appointments/:id` (detail with read-only visit status, delay, history, audit trail), edit, reschedule dialog, cancel dialog (reason required), extend-duration dialog |
| TA admin | `/admin/security-users` (create, deactivate, reactivate, reset password), `/admin/ta-approvals`, `/admin/settings` |
| Security | `/gate` (today's appointments with search and status chips), **check-in / check-out dialog** (shows interviewee details and the masked Aadhaar for physical-card verification, one confirm button), `/gate/inside` (currently inside, with elapsed time), `/gate/alerts` (active, acknowledged, unresolved alerts with remarks and escort/check-out action), time-correction dialog (reason required) |
| Shared | `/reports/daily-log` (view, print, PDF), `/reports/export` (date range, CSV/XLSX) |

### 11.2 Behaviour

- **Role-guarded routes**: a route guard reads `/auth/me`. Server RBAC is the real control, the guard is for UX.
- **Gate-desk usability**: large touch targets (≥ 44 px), search box focused on load, big status badges (`Scheduled`, `Inside`, `Overdue`, `Completed`), check-in in two taps from the list. Layout is mobile-first and tested on a phone, tablet and desktop widths.
- **Alerts**: a persistent top banner with count, red state, and an optional sound. Browsers block audio without a user gesture, so the Security screen has an "Enable alert sound" toggle that the user taps once per session.
- **SSE hook** (`useAlertStream`): native `EventSource`, refetch on events, polling fallback, visible connection indicator ("Live" / "Reconnecting"), so Security knows if real-time delivery is down.
- **Forms**: React Hook Form + Zod. The form shows the auto-calculated expected departure read-only (BR-06). Server validation remains authoritative.
- **Dates**: all rendering with `date-fns-tz` in `Asia/Kolkata`. A single `formatIST()` helper is used, no ad-hoc `toLocaleString`.
- **Print**: a `@media print` stylesheet for the daily log. The PDF is generated on the server (WeasyPrint) for a consistent layout.
- **Accessibility**: Radix primitives give keyboard and screen-reader support. `axe` checks run in Playwright.
- **State**: TanStack Query for server state. Minimal local state. No global store library is needed.

### 11.3 Frontend layout

```
frontend/
  src/
    app/            # router, providers, guards
    features/       # auth, appointments, gate, alerts, reports, admin
    components/ui/  # shadcn/ui components
    lib/            # api client (fetch + CSRF), time, zod schemas, sse
    styles/
  tests/            # Vitest + Playwright
```

The API client is generated from the FastAPI OpenAPI schema (`openapi-typescript`) so request and response types stay in sync.

---

## 12. Infrastructure and Deployment (On-Prem)

### 12.1 Server sizing (starting point)

4 vCPU, 8 GB RAM, 100 GB SSD (LUKS), Ubuntu LTS. The monitoring stack is the main RAM consumer. Application load is light (one office, tens of appointments per day).

### 12.2 Compose layout (abridged)

```yaml
services:
  nginx:    { image: registry.<gitlab>/ivms/web:${TAG}, ports: ["443:443","80:80"], depends_on: [api] }
  api:      { image: registry.<gitlab>/ivms/api:${TAG}, env_file: .env, secrets: [db_pw, enc_key, msg91_key, smtp_pw], depends_on: [postgres, redis], restart: unless-stopped }
  worker:   { image: registry.<gitlab>/ivms/api:${TAG}, command: celery -A app.worker worker -Q default,notifications -c 4, restart: unless-stopped }
  beat:     { image: registry.<gitlab>/ivms/api:${TAG}, command: celery -A app.worker beat, restart: unless-stopped }
  migrate:  { image: registry.<gitlab>/ivms/api:${TAG}, command: alembic upgrade head, restart: "no" }
  postgres: { image: postgres:16, volumes: [pgdata:/var/lib/postgresql/data], restart: unless-stopped }
  redis:    { image: redis:7, command: redis-server --requirepass ${REDIS_PW} --appendonly yes, restart: unless-stopped }
  # prometheus, grafana, loki, promtail, alertmanager, exporters ...
networks: { internal: { internal: true }, edge: {} }
```

Only `nginx` is attached to the edge network. Everything else is on an internal network. Containers that need outbound access (`worker`) use an egress network restricted by host firewall rules.

### 12.3 Nginx highlights

- `listen 443 ssl http2`, certificate and key from the internal CA, redirect 80 → 443.
- `location /` serves the SPA with `try_files $uri /index.html` and long cache headers for hashed assets.
- `location /api/` proxies to `api:8000`. `limit_req` zone on `/api/v1/auth/` (for example 10 requests per minute per IP, burst 5). Request body limit 1 MB.
- `location /api/v1/stream/` sets `proxy_buffering off; proxy_cache off; proxy_read_timeout 3600s; proxy_http_version 1.1;`.
- Security headers from 8.5.

### 12.4 Environments

| Environment | Purpose |
|---|---|
| `dev` | Developer laptops via `docker compose -f compose.dev.yml`. Mailpit for email, `LogProvider` for notifications, seeded data |
| `staging` | Same Compose on a small VM or the same VM on another port. MSG91 test sender, used for UAT and for DLT/WhatsApp template verification |
| `prod` | The production VM |

### 12.5 Release and rollback

1. GitLab builds and pushes versioned images (`api`, `web`).
2. A manual **deploy** job on the VM's GitLab runner pulls the images, runs the `migrate` service, then `docker compose up -d`.
3. Migrations are written backward-compatible (expand, then contract), so rollback is `TAG=<previous> docker compose up -d` without a schema rollback in most cases.
4. A `pg_dump` is taken automatically before every production migration.

### 12.6 Network and egress

The app is not reachable from the internet. It **does** need outbound HTTPS to MSG91 and SMTP to the company relay. Allow-list those destinations only. MSG91 sender IDs, DLT registration and WhatsApp templates are prerequisites (19.2).

### 12.7 Operations

- `chrony` for time sync. A Prometheus alert fires if clock offset exceeds 1 second.
- Logs: Docker JSON logs → Promtail → Loki. Retention 30 to 90 days. Log lines must not contain PII (a logging filter masks phone, email and Aadhaar-like patterns).
- Backups: nightly `pg_dump -Fc`, `age`-encrypted, copied to a second host, 30 days retained, quarterly restore test. Optional upgrade: pgBackRest with WAL archiving for point-in-time recovery.
- **Availability.** A single VM is a single point of failure. That fits "office hours at minimum" (NFR, target TBD) with restart policies and a documented restore (RTO a few hours, RPO 24 h with `pg_dump`, minutes with pgBackRest). A warm standby is out of scope unless the availability target is raised (19.7).

---

## 13. Observability

| Signal | Source | Action |
|---|---|---|
| Alert monitor heartbeat | `alert_monitor_last_success_timestamp` | Page IT if stale > 90 s |
| Alert latency (trigger → provider accepted) | histogram | Target p95 < 60 s |
| Notification failures / pending age | outbox metrics | IT alert on a rising failure rate, pending > 2 min |
| API latency, error rate | `prometheus-fastapi-instrumentator` | Grafana dashboard |
| Login failures / lockouts | counters | Security review |
| Queue depth, worker up | Redis / Celery exporter | |
| Postgres health, disk, backups | exporters, backup job status | Alert if no successful backup in 26 h |
| Audit chain verification | nightly job result | Alert on any failure |
| Host: disk, CPU, RAM, clock offset | node_exporter | |

Grafana dashboards: **Alerts & Delivery** (the one the Security lead cares about), **API health**, **Host & Backups**. `GET /healthz` (liveness) and `GET /readyz` (DB and Redis reachable) are used by Compose health checks.

---

## 14. Testing Strategy

| Level | Tooling | Focus |
|---|---|---|
| Unit | pytest, freezegun | State machine, delay/variance rules, expected-departure calc, grace/repeat/unresolved logic, password policy, Aadhaar masking |
| Integration | pytest + testcontainers (real Postgres and Redis) | RBAC on every endpoint × role, transactions and locking (double check-in), audit chain and trigger immutability, purge job, encrypted columns round-trip |
| Contract | Mock MSG91 server | WhatsApp success, failure, delay → SMS fallback, retries, status polling |
| Frontend unit | Vitest + React Testing Library | Forms, guards, SSE hook, IST formatting |
| E2E | Playwright (Chromium plus a mobile viewport) | **Core journey**: TA creates appointment → Security searches, verifies, checks in (late/early shown) → time passes (clock-controlled test env) → alert appears in-app → acknowledge + remarks → check-out → alert cleared → TA sees read-only status |
| Accessibility | axe in Playwright | Main screens |
| Security | bandit, pip-audit, npm audit, Trivy, gitleaks, OWASP ZAP baseline against staging | Pre-release |
| Performance | k6 or Locust (light) | 50 concurrent users, SSE connections, export of a 90-day range |
| UAT | Staging with real TA/Security users | Checklist per BRD success measures |

Quality gates in CI: ruff (lint + format), mypy (strict on `app/`), ESLint, Prettier, TypeScript `--noEmit`, test coverage threshold (e.g. 80% on backend services).

---

## 15. CI/CD (GitLab)

```
stages: lint → test → build → scan → publish → deploy
```

| Stage | Jobs |
|---|---|
| lint | ruff, mypy, ESLint, Prettier, tsc |
| test | pytest (with Postgres and Redis service containers), Vitest, Playwright (against a Compose stack) |
| build | Docker build for `api` and `web` (multi-stage, non-root user, pinned base images) |
| scan | pip-audit, bandit, npm audit, Trivy image scan, gitleaks |
| publish | Push images to the GitLab Container Registry, tag by commit SHA and release version |
| deploy | `staging` automatic on `main`. `production` **manual** on a protected tag, run by a runner on the production VM |

Branching: trunk-based with short-lived branches and merge requests requiring one review and a green pipeline. Semantic version tags (`v1.2.3`). `CHANGELOG.md` per release.

---

## 16. Repository Layout (monorepo)

```
ivms/
  backend/            # FastAPI app, Celery, migrations, tests
  frontend/           # React app
  deploy/
    compose.yml  compose.dev.yml
    nginx/  prometheus/  grafana/  loki/  alertmanager/
    scripts/          # backup, restore, deploy, verify-audit
  docs/               # runbooks, DPDP notes, API notes, UAT checklist
  .gitlab-ci.yml
  Makefile            # make dev | test | lint | migrate | seed
  README.md
```

---

## 17. BRD Traceability Matrix

| BR | Summary | Where implemented |
|---|---|---|
| BR-01 | Username/password access for TA and Security | `auth` module, sessions (8.1, 8.2) |
| BR-02 | TA creates appointments | `appointments` service and `/appointments` API |
| BR-03 | Interviewer details | `appointments` columns (6.1), form validation |
| BR-04 | Interviewee details incl. Aadhaar last 4 | `appointments` columns, encryption (6.2), masking |
| BR-05 | Interview date/time, expected arrival | `interview_at`, `expected_arrival_at` |
| BR-06 | Duration and auto expected departure | Service-computed + DB CHECK (6.1), read-only in UI |
| BR-07 | Visible to Security immediately | Same table, "today" query, SSE `appointment.created` refresh |
| BR-08 | Verify details incl. Aadhaar last 4 | Gate check-in dialog (11.1) |
| BR-09 | Check-in only on appointment date | `visits` service, IST date rule (5.3) |
| BR-10 | Arrival delay display | Derived on read, `late_tolerance_min` (5.3) |
| BR-11 | Record actual departure | `visits` check-out endpoint |
| BR-12 | Monitor un-checked-out interviewees | `scan_overdue` (7.1) |
| BR-13 | Alert after expected departure + grace, in-app and SMS/WhatsApp | Alert engine, MSG91 adapters, SSE (7.1 to 7.3) |
| BR-14 | Investigate: acknowledge, remarks, record departure | Alerts API and Security alerts screen (7.4) |
| BR-15 | No interviewee access | No interviewee accounts, no public routes besides login/signup/reset |
| BR-16 | TA self-registration with company domain and email verification | `users` signup flow + approval step (8.3) |
| BR-17 | TA manages Security accounts | `users` admin API, `/admin/security-users` |
| BR-18 | Password reset | Email reset link, TA-issued temp password for no-email Security users (8.3) |
| BR-19 | Edit before check-in | `appointments` update with state guard |
| BR-20 | Reschedule with history | `appointment_schedule_history` (6.1) |
| BR-21 | Cancel with reason before check-in | `status = cancelled`, `cancel_reason` CHECK |
| BR-22 | Fields locked after check-in except duration extension | State-machine guard, extend-duration endpoint (5.2) |
| BR-23 | Shared TA workspace | No per-owner filtering for TA role (8.4) |
| BR-24 | TA read-only arrival/departure/delay | Appointment detail + list (11.1) |
| BR-25 | Today's list, search by name/phone | In-memory filter over today's decrypted set (6.2) |
| BR-26 | Departure vs expected | Derived variance (5.3) |
| BR-27 | Currently inside list | `/gate/inside`, query on open visits |
| BR-28 | Correct actual times with reason and audit | `time_corrections`, audit entry (6.1, 9) |
| BR-29 | Complete only after departure | State machine + DB CHECK (5.2) |
| BR-30 | Repeat alerts at an interval | `next_due_at`, `repeat_count` (7.1, 7.6) |
| BR-31 | Acknowledgement logged, departure clears alert | 7.4 |
| BR-32 | No alerts for no-shows | Monitor query only sees checked-in visits (7.1) |
| BR-33 | Daily visitor log view/print | `reports` + print stylesheet + PDF (11.2) |
| BR-34 | CSV/Excel export for a date range | Streaming CSV/XLSX, range cap (e.g. 92 days), audited |
| BR-35 | Audit log | Hash-chained append-only log (Section 9) |
| BR-36 | 1-year retention then purge | Nightly purge job (Section 10) |

NFR mapping: HTTPS (12.3), encryption at rest (6.2, 12.7), alert latency (7.1, 13), failed-send visibility (6.1 `notification_deliveries`, Security UI), responsive UI (11.2), audit immutability (9.3), role-based access (8.4).

---

## 18. Delivery Roadmap

Effort is expressed in relative size. Calendar estimates depend on team size (assume 2 backend, 2 frontend, 1 QA/DevOps part-time).

| Phase | Scope | Exit criteria |
|---|---|---|
| **0. Foundations** | Repo, Compose dev stack, CI pipeline, base FastAPI/React apps, Alembic, logging/metrics scaffolding, VM prep (LUKS, Docker, internal-CA cert), DB roles | CI green, empty app served over HTTPS on staging |
| **1. Auth and users** | Login, sessions, CSRF, password policy, lockout, TA signup + verify + approval, Security account admin, password reset, CLI bootstrap, audit writer (hash chain) | All auth flows E2E-tested, audit chain verified |
| **2. Appointments (TA)** | Create/edit/reschedule/cancel, schedule history, duration logic, TA list/calendar/detail, encryption of PII columns | TA journey demo-able, RBAC tests pass |
| **3. Security gate** | Today list + search, check-in/out, delay display, currently inside, time corrections, status lifecycle | Gate flow demo-able on phone and PC |
| **4. Alerts** | Celery monitor, alert state machine, outbox, MSG91 WhatsApp + SMS adapters, SSE, acknowledge/remarks, unresolved handling, dead-man's switch | Alert latency < 60 s in staging, fallback proven with real MSG91 test numbers |
| **5. Reports, retention** | Daily log + print/PDF, CSV/XLSX export, purge job, audit verifier, backups and restore drill | Purge dry-run reviewed, restore tested |
| **6. Hardening and go-live** | Security scan fixes, ZAP baseline, load test, accessibility pass, UAT, runbooks, training, production deployment, hypercare | UAT sign-off (BRD section 14), InfoSec/Legal sign-off |

**Long-lead items that should start in Phase 0**: MSG91 account, DLT registration and WhatsApp template approval, internal-CA certificate, VM/network and firewall requests, SMTP relay access, company-domain allow-list, Security desk numbers.

---

## 19. Open Decisions, Risks and Assumptions

### 19.1 Decisions that change the BRD

| # | Item | Proposed | Owner |
|---|---|---|---|
| 1 | TA signup approval step | The BRD says verified self-registration is enough (BR-16). This plan adds approval by an existing TA to address open item #6. Update BR-16 and Section 4.1 of the BRD, or revert to verification-only | TA / InfoSec |
| 2 | Settings editing | Grace, repeat, max repeats, close time and late tolerance are editable by TA in the UI and audited. Recipient numbers are deployment config only | TA / Security |

### 19.2 External dependencies and lead time

- **MSG91**: DLT registration (entity, sender ID, SMS templates) is mandatory for SMS in India. WhatsApp requires business verification and Meta-approved templates. Both can take days to weeks. Verify current MSG91 API details and rate limits against their documentation when building the adapter.
- Internal-CA certificate and DNS name, SMTP relay credentials, Security desk numbers, company email domain(s).

### 19.3 Assumed behaviours to confirm

- Duration extension that moves the trigger into the future returns a `Pending Checkout` appointment to `Checked-in` and closes the alert (5.2).
- Acknowledging an alert does **not** stop repeats. Only check-out does (BR-30, BR-31).
- Check-out stores server time. Other times go through correction with a reason.
- Late tolerance 0 min. No early-departure flag (open items #13, #9).
- `alert_max_repeats = 8` and `office_close_time = 21:00` are placeholders (open item #11).

### 19.4 Technical risks

| Risk | Mitigation |
|---|---|
| WhatsApp delivery is unreliable or template-rejected | SMS fallback (7.2), failure visibility, template approval started in Phase 0 |
| MSG91 cannot call back into a LAN-only app | Poll delivery status (outbound). A locked-down webhook is an option for InfoSec to approve |
| Single VM failure means no alerts | Restart policies, heartbeat monitoring, documented restore. Warm standby if the availability target is raised |
| Clock drift affects alerts | chrony, DB clock as time source, offset alert |
| Celery beat misconfigured as two instances | One `beat` service only. The scan is idempotent and row-locked, so duplicates cannot double-alert |
| Audit chain writes serialised by advisory lock | Acceptable at expected volume. Monitored |
| Lockout can be abused to lock out colleagues on the LAN | 15-minute lock, TA unlock, per-username counter with IP rate limit |
| `pgcrypto` key sent to the database | Mitigations in 6.2, app-layer alternative available |

### 19.5 Open questions for InfoSec / business

1. Session timeouts per role (8.1) and the exact lockout duration.
2. How Security users without an email reset passwords (TA-issued temp password proposed).
3. Allowed TA email domain(s) (open item #4).

### 19.6 Compliance questions for Legal / InfoSec

1. Retention of free-text reasons and remarks in the audit log after purge (9.2).
2. Backup retention window versus the 1-year purge (10). 30 days proposed.
3. Whether `pgcrypto` (key in the DB session) or app-layer encryption is preferred (6.2).
4. Approval of storing phone, email and Aadhaar last 4 (open item #7).

### 19.7 Availability target

The BRD says "available during office hours at minimum (target to be confirmed)". The plan assumes a single VM with restart policies. If the business needs a higher target (for example 99.9% or after-hours alerts), add a standby VM with Postgres streaming replication and a failover runbook.

### 19.8 Out of scope (unchanged from BRD)

Interviewee access, walk-ins, no-show alerts, multi-round appointments, multi-office/time zones, HR directory integration, full Aadhaar storage, Super-Admin role, native mobile app, badge printing, companion/vehicle tracking, and reporting beyond the daily log and CSV/XLSX export.

---

*End of document.*
