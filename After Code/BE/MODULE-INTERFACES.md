# Backend: Cross-Module Interfaces

The Python-level seams between backend modules. Teams code against these names so that modules can be built in parallel and stubbed. Changing a signature here needs agreement from the owner and every consumer. The HTTP seams are in [API-CONTRACT.md](API-CONTRACT.md).

## 1. Table ownership

| Table | Owner module | Migration |
|---|---|---|
| (extensions, DB roles) | MIG | `0001_extensions_roles` |
| `users`, `email_verification_tokens`, `password_reset_tokens` | USERS (`users`), AUTH (tokens) | `0002_users_auth` |
| `sessions` | AUTH | `0002_users_auth` |
| `audit_log` (+ triggers, grants) | AUDIT | `0003_audit_log` |
| `app_settings` | SET | `0004_app_settings` |
| `appointments`, `appointment_schedule_history` | APPT | `0005_appointments` |
| `visits`, `time_corrections` | VISIT | `0006_visits` |
| `alerts`, `notification_deliveries` | ALERT (`alerts`), NOTIF (`notification_deliveries`) | `0007_alerts_notifications` |
| purge grants | RET | `0008_purge_grants` |

Only the owner module's `repository.py` queries its tables. Other modules call the owner's `service.py`.

## 2. Interfaces

### CORE (`app.core`)

| Name | Signature and meaning |
|---|---|
| `core.config.get_settings()` | Cached `pydantic-settings` object (DB URL, Redis URL, secret file paths, allow-listed email domains, recipient labels, base URL, `env`) |
| `core.db.get_session()` | FastAPI dependency yielding an `AsyncSession`. `core.db.sync_session()` context manager for Celery tasks. Services receive the session as the first argument `db` and never commit. The router dependency (or the Celery task wrapper) commits once at the end |
| `core.clock.Clock` | Protocol with `now() -> datetime` (UTC, aware). `SystemClock` and `FrozenClock` for tests. Injected into services that need wall time. Decisions that must match the DB (alert scan, "overdue") use SQL `now()` instead |
| `core.time` | `IST = ZoneInfo("Asia/Kolkata")`, `to_ist(dt)`, `ist_date(dt) -> date`, `ist_day_range(d: date) -> tuple[datetime, datetime]` (start inclusive, end exclusive, UTC aware), `ist_today(clock) -> date`, `parse_ist_time("HH:MM") -> time` |
| `core.errors` | `AppError(code, http_status, message, details=None, fields=None)` plus subclasses `ValidationFailed`, `Unauthenticated`, `Forbidden`, `NotFound`, `Conflict`, `InvalidState`. The global handler renders the envelope. Module errors subclass `AppError` and use a code from the contract |
| `core.security` | `hash_password`, `verify_password` (Argon2id), `generate_token() -> (raw, hash)`, `hash_token(raw)`, `constant_time_equals` |
| `core.crypto` | `encrypt_text(db, plaintext) -> bytes`, `decrypt_text(db, ciphertext) -> str` (pgcrypto, key from secret) and the `EncryptedText` SQLAlchemy `TypeDecorator`. Key version stored with the value |
| `core.events` | `publish_after_commit(db, event: str, payload: dict[str, str])` registers a Redis publish to run after the transaction commits. Payload is IDs only. Channel `ivms:events` |
| `core.pagination` | `encode_cursor(sort_values) -> str`, `decode_cursor(str)`, `Page[T]` model |
| `core.logging` | `structlog` config, PII masking processor, `request_id` context var |
| `core.metrics` | Prometheus registry helpers. Metric names used by other modules are defined here |
| `core.deps` | `get_current_user`, `require_role(*roles)`, `require_csrf` (implemented by AUTH, re-exported here for routers) |

### AUDIT (`app.audit.service`)

```python
async def record(db, *, actor: Actor | None, action: str, entity_type: str, entity_id: UUID,
                 data: Mapping[str, JsonScalar | list | dict] | None = None) -> None
def record_sync(db, *, actor, action, entity_type, entity_id, data=None) -> None   # Celery
```

`Actor = (user_id: UUID, role: Role)`. `None` means the system. `action` must be in the contract list (validated against an enum). `data` is checked against a PII deny-list (keys like `phone`, `email`, `aadhaar`, `name`). Always called inside the caller's transaction.

### USERS (`app.users.service`)

`get_by_id(db, id)`, `get_by_username(db, username)`, `get_by_email(db, email)`, `create_ta_signup(db, data) -> User`, `mark_email_verified(db, user_id)`, `list_ta_approvers_emails(db) -> list[str]`, `set_password(db, user_id, new_hash, must_change=False)`, `register_failed_login(db, user)`, `reset_failed_logins(db, user)`.

### AUTH (`app.auth`)

`deps.get_current_user` (loads the session, enforces status, idle and absolute timeouts, and `must_change_password`), `deps.require_role`, `deps.require_csrf`, `service.revoke_all_sessions(db, user_id)` (called by USERS on deactivate and password reset), `service.issue_email_verification(db, user)`, `service.validate_password(plain, *, username, email)` (policy, raises `PasswordPolicyError`).

### SET (`app.settings.service`)

```python
@dataclass(frozen=True)
class AlertSettings: grace_min: int; repeat_min: int; max_repeats: int; office_close_time: time; delivery_fallback_seconds: int
async def get_alert_settings(db) -> AlertSettings
async def get_late_tolerance_min(db) -> int
def get_alert_settings_sync(db) -> AlertSettings          # Celery
```

Read through a short in-process cache (TTL 30 s, invalidated on update in the same process). The alert monitor always reads settings fresh per tick.

### APPT (`app.appointments`)

| Name | Meaning |
|---|---|
| `models.Appointment` | SQLAlchemy model. Encrypted fields use `EncryptedText` |
| `state.can_transition(frm, to)`, `state.assert_transition(appt, to)` | The one place that holds the state machine. Raises `InvalidState` |
| `service.get_for_update(db, appointment_id) -> Appointment` | `SELECT ... FOR UPDATE`. Raises `NotFound` |
| `service.build_out(db, appts: Sequence[Appointment], *, with_alert=True) -> list[AppointmentOut]` | The one serializer for the contract `Appointment` shape. Joins visit, alert and users, computes variances through `visits.service.compute_variances`, and masks Aadhaar. Used by APPT, VISIT and ALERT routers |
| `service.list_for_ist_date(db, d: date, *, statuses=None) -> list[Appointment]` | Used by VISIT for "today" |
| `service.apply_status(db, appt, to, *, actor)` | Applies a transition through `state` and updates `updated_at`. Used by VISIT and ALERT |
| `service.extend_duration(...)` | Calls `alerts.service.on_duration_extended(db, appt)` after the change |

### VISIT (`app.visits.service`)

| Name | Meaning |
|---|---|
| `check_in(db, *, appointment_id, actor) -> Appointment` | Locks, checks IST date and state, inserts `visits`, sets `checked_in`, audit, publishes `visit.updated` |
| `check_out(db, *, appointment_id, actor, remarks=None) -> Appointment` | Sets departure, status `completed`, calls `alerts.service.clear_for_appointment(db, appointment_id, reason="checked_out", actor=actor)`, audit, publishes `visit.updated` |
| `correct_time(db, *, appointment_id, field, new_value, reason, actor)` | Writes `time_corrections`, audit |
| `compute_variances(appt, visit, *, late_tolerance_min) -> tuple[Variance \| None, Variance \| None]` | Pure function. No DB |
| `list_inside(db) -> list[tuple[Appointment, int]]` | Open visits with minutes inside |
| `get_visit(db, appointment_id) -> Visit \| None` | Used by APPT, ALERT and REPORT |

### ALERT (`app.alerts.service`)

| Name | Meaning |
|---|---|
| `scan_overdue(db, *, clock) -> ScanResult` | One monitor tick (the SQL in tech plan 7.1). Called by `alerts.tasks.scan_overdue_task`. Idempotent |
| `clear_for_appointment(db, appointment_id, *, reason: AlertClearReason, actor)` | Sets `cleared`, `cleared_at`, `clear_reason`, cancels pending deliveries via `notifications.service.cancel_pending_for_alert`, audit, publishes `alert.cleared`. No-op if no open alert |
| `on_duration_extended(db, appt)` | Applies the rule in tech plan 5.2 and 19.3: if the new trigger time is in the future and the status is `pending_checkout`, set status back to `checked_in` and clear with reason `extended`. Always recomputes `next_due_at` |
| `acknowledge(db, alert_id, actor)`, `add_remarks(db, alert_id, remarks, actor)` | Security actions |
| `list_alerts(db, *, states, date, cursor, limit)`, `get_alert(db, id)` | Read |
| `mark_unresolved(db, alert)` | Max repeats or office close reached |

### NOTIF (`app.notifications`)

| Name | Meaning |
|---|---|
| `service.enqueue_for_alert(db, alert_id, *, kind: Literal["raised","repeat"])` | Inserts one `notification_deliveries` row per recipient label and channel `whatsapp` (status `pending`). Registers the Celery task `send_notification(delivery_id)` to be dispatched after commit |
| `service.cancel_pending_for_alert(db, alert_id)` | Marks `pending` rows `cancelled` |
| `tasks.send_notification(delivery_id)` | WhatsApp first, SMS fallback, retries, status polling. Loads message variables from the DB by ID at send time (no PII in the task args) |
| `tasks.poll_delivery_status()` | Beat task. Polls MSG91 for `sent` rows |
| `providers.base.NotificationProvider` | The `Protocol` from tech plan 7.2. Implementations `Msg91WhatsApp`, `Msg91Sms`, `LogProvider` |
| `email.send_email(template: str, to: str, variables: Mapping) -> None` | Queues the task `send_email_task`. Templates: `verify_email`, `reset_password`, `ta_approval_request`, `ta_approved`, `ta_rejected` |

### REPORT / RET

`reports.service.daily_log(db, d)`, `reports.service.stream_export(db, date_from, date_to, fmt)` (generator of bytes). `retention.service.purge(db_purge_role, *, cut_off, dry_run) -> PurgeResult` and the Celery task `retention.tasks.purge_task`.

## 3. Events (Redis channel `ivms:events`)

Published only through `core.events.publish_after_commit`. Names and payloads are in API-CONTRACT.md Section 4. The ALERT module owns the SSE endpoint that subscribes and fans out.

| Event | Published by |
|---|---|
| `appointment.created`, `appointment.updated`, `appointment.cancelled` | APPT |
| `visit.updated` | VISIT |
| `alert.raised`, `alert.updated`, `alert.cleared` | ALERT |

## 4. Celery task registry

| Task | Module | Queue | Schedule |
|---|---|---|---|
| `alerts.scan_overdue_task` | ALERT | `default` | beat, every 30 s |
| `notifications.send_notification` | NOTIF | `notifications` | on demand |
| `notifications.poll_delivery_status` | NOTIF | `notifications` | beat, every 15 s |
| `notifications.send_email_task` | NOTIF | `notifications` | on demand |
| `audit.verify_chain_task` | AUDIT | `default` | beat, nightly 03:00 IST |
| `retention.purge_task` | RET | `default` | beat, nightly 02:00 IST |
| `core.heartbeat_task` | WORKER | `default` | beat, every 30 s (worker liveness metric) |
