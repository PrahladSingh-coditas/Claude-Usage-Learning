# API Contract (v1)

The single contract between `BE/` and `FE/`. Backend implements it. Frontend consumes it through types generated from the FastAPI OpenAPI schema (`openapi-typescript`). Module specs refer to endpoints by the names in this file.

Change rule: any change to an endpoint, field, enum or error code is made here first, in the same merge request that changes the code, and announced to both teams.

---

## 1. Conventions

| Topic | Rule |
|---|---|
| Base path | `/api/v1`. Same origin as the SPA, so there is no CORS. |
| Auth | Session cookie (`HttpOnly; Secure; SameSite=Lax`). Unsafe methods (`POST/PUT/PATCH/DELETE`) must send `X-CSRF-Token` with the value from `GET /auth/me`. |
| Format | JSON, UTF-8. Field names are `snake_case`. |
| IDs | UUID strings. |
| Timestamps | ISO 8601 with offset, for example `2026-12-01T10:30:00+05:30`. The server accepts any offset-aware value and stores UTC. It returns UTC (`Z`). The client always renders in `Asia/Kolkata`. Naive timestamps are rejected (`VALIDATION_ERROR`). |
| Dates | `YYYY-MM-DD`, interpreted as an IST calendar date. |
| Pagination | Cursor based: `?limit=50&cursor=<opaque>`. Response: `{ "items": [...], "next_cursor": "<opaque>" \| null }`. Max `limit` is 100 (500 for the calendar endpoint). |
| Empty body actions | Action endpoints (`/check-in`, `/deactivate` and so on) accept `{}` or no body. |
| PII | Aadhaar is only ever returned as `aadhaar_masked` (`XXXX-XXXX-1234`). The API never returns a raw `aadhaar_last4`. It accepts `aadhaar_last4` (4 digits) on create and on edit only. |
| Server time | The client never sends a timestamp for check-in or check-out. Time corrections send a value and a reason. |
| Caching | `Cache-Control: no-store` on every `/api` response. |

### 1.1 Error envelope

Every non-2xx response:

```json
{ "error": { "code": "INVALID_STATE", "message": "Human readable message", "fields": { "duration_min": "must be greater than 0" } } }
```

`fields` is present only for `VALIDATION_ERROR`. Keys use the request field names (dot notation for nested).

### 1.2 Error codes

| Code | HTTP | When |
|---|---|---|
| `VALIDATION_ERROR` | 422 | Body or query fails validation |
| `UNAUTHENTICATED` | 401 | No valid session, expired or revoked session |
| `INVALID_CREDENTIALS` | 401 | Wrong username or password (generic, no user enumeration) |
| `ACCOUNT_LOCKED` | 423 | Lockout active. Response includes `locked_until` in `error.details` |
| `ACCOUNT_NOT_ACTIVE` | 403 | Status is pending verification, pending approval, inactive or rejected. `error.details.status` tells which |
| `PASSWORD_CHANGE_REQUIRED` | 403 | `must_change_password` is set. Only `/auth/change-password`, `/auth/me`, `/auth/logout` are allowed |
| `FORBIDDEN` | 403 | Role not allowed |
| `CSRF_FAILED` | 403 | Missing or wrong `X-CSRF-Token` |
| `NOT_FOUND` | 404 | Entity does not exist (or the caller may not know it exists) |
| `CONFLICT` | 409 | Uniqueness conflict (username, email) or optimistic concurrency conflict |
| `INVALID_STATE` | 409 | Action not allowed in the current appointment or alert state. `error.details.status` has the current state |
| `CHECKIN_WRONG_DATE` | 409 | Check-in attempted when the IST date is not the appointment date (BR-09) |
| `ALREADY_CHECKED_IN` | 409 | Second check-in (double click or two desks) |
| `ALREADY_CHECKED_OUT` | 409 | Second check-out |
| `DURATION_NOT_INCREASED` | 422 | Extend-duration value is not greater than the current duration |
| `PASSWORD_POLICY` | 422 | Password fails policy. `error.fields.password` carries the reason |
| `TOKEN_INVALID` | 400 | Verification or reset token is unknown, used or expired |
| `EMAIL_DOMAIN_NOT_ALLOWED` | 422 | Signup email is not on the allow-listed domain |
| `EXPORT_RANGE_TOO_LARGE` | 422 | Export range exceeds the cap (default 92 days) |
| `RATE_LIMITED` | 429 | Too many requests. `Retry-After` header set |
| `INTERNAL_ERROR` | 500 | Unexpected. Response carries a `request_id` in `error.details` for log lookup |

Every response also carries an `X-Request-ID` header.

---

## 2. Shared types

### 2.1 Enums

| Enum | Values |
|---|---|
| `Role` | `ta`, `security` |
| `UserStatus` | `pending_verification`, `pending_approval`, `active`, `inactive`, `rejected` |
| `AppointmentStatus` | `scheduled`, `checked_in`, `pending_checkout`, `completed`, `cancelled` |
| `AlertState` | `open`, `acknowledged`, `cleared`, `unresolved` |
| `AlertClearReason` | `checked_out`, `extended`, `cancelled` |
| `DeliveryChannel` | `inapp`, `whatsapp`, `sms` |
| `DeliveryStatus` | `pending`, `sent`, `delivered`, `failed`, `cancelled` |
| `VarianceKind` | `on_time`, `late`, `early` |
| `CorrectionField` | `arrival`, `departure` |

### 2.2 Objects

**`User`**

```json
{ "id": "uuid", "full_name": "string", "username": "string", "email": "string|null", "mobile": "string|null",
  "role": "Role", "status": "UserStatus", "must_change_password": false, "created_at": "ts" }
```

**`Variance`** (derived on read, never stored)

```json
{ "kind": "VarianceKind", "minutes": 12 }
```

`minutes` is always a non-negative integer. `kind = on_time` means `minutes = 0`. The UI builds the text ("Late by 12 min"). Arrival uses `late_tolerance_min` from settings. Departure compares actual with expected departure (BR-26).

**`VisitSummary`** (null when the appointment has no visit yet)

```json
{ "actual_arrival_at": "ts", "arrival_recorded_by": { "id": "uuid", "full_name": "string" },
  "arrival_variance": "Variance",
  "actual_departure_at": "ts|null", "departure_recorded_by": { "id": "uuid", "full_name": "string" } ,
  "departure_variance": "Variance|null", "was_corrected": false }
```

**`Appointment`** (list item and detail share this shape; the detail adds the three extra fields in 3.3)

```json
{
  "id": "uuid",
  "status": "AppointmentStatus",
  "interviewer": { "name": "string", "employee_id": "string", "department": "string|null", "email": "string|null", "phone": "string|null" },
  "interviewee": { "full_name": "string", "phone": "string", "email": "string", "position": "string", "aadhaar_masked": "XXXX-XXXX-1234" },
  "interview_at": "ts",
  "expected_arrival_at": "ts",
  "duration_min": 60,
  "expected_departure_at": "ts",
  "cancel_reason": "string|null",
  "visit": "VisitSummary|null",
  "open_alert": "AlertSummary|null",
  "created_by": { "id": "uuid", "full_name": "string" },
  "created_at": "ts",
  "updated_at": "ts"
}
```

**`AlertSummary`**

```json
{ "id": "uuid", "state": "AlertState", "first_raised_at": "ts", "repeat_count": 2,
  "minutes_overdue": 27, "acknowledged_by": { "id": "uuid", "full_name": "string" } , "acknowledged_at": "ts|null", "remarks": "string|null" }
```

---

## 3. Endpoints

Roles: **P** = public, **A** = any authenticated user, **TA**, **SEC**. Unless stated, every endpoint requires a session and CSRF for unsafe methods.

### 3.1 Auth (module `auth`)

| Method and path | Role | Request | Response | Notes |
|---|---|---|---|---|
| `POST /auth/login` | P | `{ username, password }` | `200 { user: User, csrf_token }` | Sets cookie. Errors: `INVALID_CREDENTIALS`, `ACCOUNT_LOCKED`, `ACCOUNT_NOT_ACTIVE`, `RATE_LIMITED` |
| `POST /auth/logout` | A | none | `204` | Revokes the session |
| `GET /auth/me` | A | none | `200 { user: User, csrf_token }` | Also used by the route guard |
| `POST /auth/signup` | P | `{ full_name, username, email, password, mobile? }` | `202 { message }` | TA only. Sends the verification email. Errors: `EMAIL_DOMAIN_NOT_ALLOWED`, `PASSWORD_POLICY`, `CONFLICT` |
| `POST /auth/verify-email` | P | `{ token }` | `200 { status: "pending_approval" }` | `TOKEN_INVALID` |
| `POST /auth/resend-verification` | P | `{ email }` | `202` | Always 202 (no enumeration) |
| `POST /auth/forgot-password` | P | `{ email }` | `202` | Always 202 |
| `POST /auth/reset-password` | P | `{ token, new_password }` | `204` | `TOKEN_INVALID`, `PASSWORD_POLICY`. Revokes all the user's sessions |
| `POST /auth/change-password` | A | `{ current_password, new_password }` | `204` | Clears `must_change_password` |

### 3.2 Users (module `users`), TA only

| Method and path | Request | Response | Notes |
|---|---|---|---|
| `GET /users/security` | `?status=active\|inactive` | `{ items: User[] }` | |
| `POST /users/security` | `{ full_name, username, mobile?, email? }` | `201 { user: User, temporary_password }` | The temporary password is shown once. `must_change_password = true` |
| `PATCH /users/security/{id}` | `{ full_name?, mobile?, email? }` | `User` | |
| `POST /users/security/{id}/deactivate` | none | `User` | Revokes sessions in the same transaction |
| `POST /users/security/{id}/reactivate` | none | `User` | |
| `POST /users/security/{id}/reset-password` | none | `{ temporary_password }` | Shown once. Revokes sessions |
| `POST /users/security/{id}/unlock` | none | `User` | Clears lockout |
| `GET /users/ta-approvals` | `?status=pending_approval\|rejected` | `{ items: User[] }` | |
| `POST /users/ta-approvals/{id}/approve` | none | `User` | `FORBIDDEN` if approver is the same user. Notifies the applicant by email |
| `POST /users/ta-approvals/{id}/reject` | `{ reason? }` | `User` | |

### 3.3 Appointments (module `appointments`)

| Method and path | Role | Request | Response | Notes |
|---|---|---|---|---|
| `GET /appointments` | TA | `?date_from&date_to&status&q&interviewer&cursor&limit` | `Page<Appointment>` | `q` matches interviewee name or position. All TA users see all appointments (BR-23). Default sort: `interview_at` desc |
| `GET /appointments/calendar` | TA | `?from&to` (dates, max 42 days) | `{ items: Appointment[] }` | Includes every status, cancelled too. UI groups by day or week |
| `POST /appointments` | TA | `AppointmentInput` (below) | `201 Appointment` | |
| `GET /appointments/{id}` | TA | none | `Appointment & { schedule_history: ScheduleHistory[], corrections: Correction[], alerts: AlertSummary[] }` | Read-only visit status, delay and history (BR-24) |
| `PATCH /appointments/{id}` | TA | Any `AppointmentInput` fields | `Appointment` | Only while `scheduled`. Otherwise `INVALID_STATE`. Does not change interview time or arrival. Use reschedule for that |
| `POST /appointments/{id}/reschedule` | TA | `{ interview_at, expected_arrival_at, duration_min, reason? }` | `Appointment` | Only while `scheduled`. Writes schedule history (BR-20) |
| `POST /appointments/{id}/cancel` | TA | `{ reason }` (mandatory, 1 to 500 chars) | `Appointment` | Only while `scheduled` (BR-21) |
| `POST /appointments/{id}/extend-duration` | TA | `{ duration_min }` (the new total) | `Appointment` | Only while `checked_in` or `pending_checkout` (BR-22). `DURATION_NOT_INCREASED` if not greater |
| `GET /appointments/{id}/audit` | TA | `?cursor&limit` | `Page<AuditEntry>` | Audit trail of this appointment |

**`AppointmentInput`**

```json
{
  "interviewer": { "name": "req", "employee_id": "req", "department": "opt", "email": "opt", "phone": "opt" },
  "interviewee": { "full_name": "req", "phone": "req", "email": "req", "position": "req", "aadhaar_last4": "req, 4 digits" },
  "interview_at": "ts req",
  "expected_arrival_at": "ts req, must be <= interview_at",
  "duration_min": "int req, 5 to 480"
}
```

`expected_departure_at` is never accepted in a request (BR-06). A request that contains it fails with `VALIDATION_ERROR`.

**`ScheduleHistory`**: `{ previous_interview_at, previous_expected_arrival_at, previous_duration_min, changed_by: {id, full_name}, changed_at, reason|null }`

**`Correction`**: `{ id, field: CorrectionField, old_value: ts, new_value: ts, reason, corrected_by: {id, full_name}, corrected_at }`

### 3.4 Gate / visits (module `visits`), SEC only

| Method and path | Request | Response | Notes |
|---|---|---|---|
| `GET /gate/today` | `?q&status` | `{ items: Appointment[], server_time: ts }` | Today's appointments in IST, excluding `cancelled`. `q` filters by name or phone in memory (BR-25). Sorted by `expected_arrival_at` |
| `GET /gate/appointments/{id}` | none | `Appointment` | Verification view (BR-08). The read is audited as `visit.verify_view`. Only for appointments dated today |
| `POST /gate/appointments/{id}/check-in` | none | `Appointment` | Server timestamp. Errors: `CHECKIN_WRONG_DATE`, `ALREADY_CHECKED_IN`, `INVALID_STATE` |
| `POST /gate/appointments/{id}/check-out` | `{ remarks? }` | `Appointment` | Server timestamp. Clears any open alert. Errors: `INVALID_STATE`, `ALREADY_CHECKED_OUT` |
| `GET /gate/inside` | none | `{ items: (Appointment & { minutes_inside: int })[], server_time: ts }` | Checked in and not checked out, includes `pending_checkout` |
| `POST /gate/appointments/{id}/corrections` | `{ field: CorrectionField, new_value: ts, reason }` | `Appointment` | Reason mandatory (BR-28). Rules in the `visits` spec (arrival <= departure, not in the future) |
| `GET /gate/appointments/{id}/corrections` | none | `{ items: Correction[] }` | |

### 3.5 Alerts (module `alerts`)

| Method and path | Role | Request | Response | Notes |
|---|---|---|---|---|
| `GET /alerts` | SEC, TA (read-only) | `?state=open,acknowledged,unresolved,cleared&date&cursor&limit` | `Page<Alert>` | Default: `open,acknowledged,unresolved` |
| `GET /alerts/{id}` | SEC, TA | none | `Alert` | Includes deliveries |
| `POST /alerts/{id}/acknowledge` | SEC | none | `Alert` | Logs user and time. Repeats continue (BR-30) |
| `POST /alerts/{id}/remarks` | SEC | `{ remarks }` (1 to 1000 chars) | `Alert` | Appends or replaces the remark. Rule in the `alerts` spec |
| `GET /stream/alerts` | SEC | none | `text/event-stream` | See 4 |

**`Alert`**

```json
{
  "id": "uuid", "appointment": "Appointment", "state": "AlertState",
  "first_raised_at": "ts", "last_sent_at": "ts|null", "next_due_at": "ts|null", "repeat_count": 3, "minutes_overdue": 42,
  "acknowledged_by": { "id": "uuid", "full_name": "string" }, "acknowledged_at": "ts|null", "remarks": "string|null",
  "cleared_at": "ts|null", "clear_reason": "AlertClearReason|null",
  "deliveries": [ { "id": "uuid", "channel": "DeliveryChannel", "status": "DeliveryStatus", "attempts": 1, "last_error": "string|null", "sent_at": "ts|null", "delivered_at": "ts|null" } ]
}
```

`deliveries[].last_error` is a short code or text. It never contains a phone number. Recipients appear only as `recipient_label` ("Desk 1").

### 3.6 Reports (module `reports`), TA and SEC

| Method and path | Request | Response | Notes |
|---|---|---|---|
| `GET /reports/daily-log` | `?date=YYYY-MM-DD` | `{ date, rows: DailyLogRow[], generated_at }` | Defaults to today. Includes completed, checked-in and scheduled. Cancelled rows are marked |
| `GET /reports/daily-log.pdf` | `?date` | `application/pdf` | Server-side WeasyPrint |
| `GET /reports/export` | `?from&to&format=csv\|xlsx` | File download (streamed) | Range cap 92 days (`EXPORT_RANGE_TOO_LARGE`). Audited as `report.export` |

**`DailyLogRow`**: `{ appointment_id, interviewee_name, interviewer_name, position, expected_arrival_at, actual_arrival_at, arrival_variance, expected_departure_at, actual_departure_at, departure_variance, status }`

The export has the same columns plus interviewee phone, email, aadhaar_masked, interviewer employee ID and department, interview time, duration, who recorded arrival and departure, correction flag, cancel reason. Cells starting with `= + - @` are prefixed with `'`.

### 3.7 Settings (module `settings`)

| Method and path | Role | Request | Response |
|---|---|---|---|
| `GET /settings` | A | none | `{ alert_grace_min, alert_repeat_min, alert_max_repeats, office_close_time, late_tolerance_min, delivery_fallback_seconds }` |
| `PATCH /settings` | TA | Any subset of the keys above | Same as GET. Audited with old and new values |

Value rules: `alert_grace_min` 0 to 120, `alert_repeat_min` 1 to 120, `alert_max_repeats` 1 to 50, `office_close_time` `HH:MM` (IST), `late_tolerance_min` 0 to 60, `delivery_fallback_seconds` 10 to 600.

### 3.8 Audit (module `audit`), TA only

| Method and path | Request | Response |
|---|---|---|
| `GET /audit` | `?entity_type&entity_id&actor_user_id&action&from&to&cursor&limit` | `Page<AuditEntry>` |

**`AuditEntry`**: `{ id, occurred_at, actor: { id, full_name, role } | null, action, entity_type, entity_id, data: object }`. `data` never holds PII. A system actor is `null`.

### 3.9 Health (module `core`)

| Method and path | Role | Response |
|---|---|---|
| `GET /healthz` | P | `200 { status: "ok" }`. Liveness only. Not under `/api/v1` |
| `GET /readyz` | P | `200` when Postgres and Redis answer, `503` otherwise. Not under `/api/v1` |

---

## 4. Server-Sent Events (`GET /api/v1/stream/alerts`)

- `Content-Type: text/event-stream`. SEC only. Cookie-authenticated. A comment line (`: ping`) every 15 seconds.
- Events carry **IDs only**. The client then refetches the data through the normal API.

| Event name | Payload | Client reaction |
|---|---|---|
| `alert.raised` | `{ "alert_id", "appointment_id" }` | Refetch active alerts, show banner, play sound if enabled |
| `alert.updated` | `{ "alert_id", "appointment_id" }` | Refetch alerts |
| `alert.cleared` | `{ "alert_id", "appointment_id" }` | Refetch alerts and the inside list |
| `appointment.created` | `{ "appointment_id" }` | Refetch today's list (BR-07) |
| `appointment.updated` | `{ "appointment_id" }` | Refetch today's list and that appointment |
| `appointment.cancelled` | `{ "appointment_id" }` | Refetch today's list |
| `visit.updated` | `{ "appointment_id" }` | Refetch today's list and the inside list (another desk checked someone in or out) |

The stream does not replay missed events. On every (re)connect the client refetches the lists. If the stream is down for more than 30 s, the client polls every 15 s.

---

## 5. Authorisation summary

| Area | TA | Security |
|---|:-:|:-:|
| `/auth/*` | public or own session | public or own session |
| `/users/*` | yes | no |
| `/appointments/*` | yes | no |
| `/gate/*` | no | yes |
| `/alerts` (GET) | yes (read-only) | yes |
| `/alerts/*` (POST) and `/stream/alerts` | no | yes |
| `/reports/*` | yes | yes |
| `/settings` GET | yes | yes |
| `/settings` PATCH | yes | no |
| `/audit` | yes | no |

---

## 6. Audit actions written by the API

Action names used in `audit_log.action`. The `audit` module owns this list.

`auth.login_success`, `auth.login_failure`, `auth.lockout`, `auth.logout`, `auth.password_reset_requested`, `auth.password_reset_completed`, `auth.password_changed`, `user.signup`, `user.email_verified`, `user.approved`, `user.rejected`, `user.security_created`, `user.updated`, `user.deactivated`, `user.reactivated`, `user.temp_password_issued`, `user.unlocked`, `appointment.create`, `appointment.update`, `appointment.reschedule`, `appointment.cancel`, `appointment.extend_duration`, `visit.verify_view`, `visit.check_in`, `visit.check_out`, `visit.correction`, `alert.raised`, `alert.repeated`, `alert.acknowledged`, `alert.remarks`, `alert.cleared`, `alert.unresolved`, `notification.sent`, `notification.failed`, `report.export`, `report.daily_log_view`, `settings.update`, `retention.purge`, `audit.verify`.
