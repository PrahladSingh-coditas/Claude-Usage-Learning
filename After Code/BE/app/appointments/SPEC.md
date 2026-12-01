# Appointments (BE/app/appointments/)

| Item | Detail |
|---|---|
| Module ID | APPT |
| Path | BE/app/appointments/ |
| Layer | Backend |
| Roadmap phase | 2 |
| Suggested skills | FastAPI, SQLAlchemy 2.0 (async), Postgres constraints and locking, pgcrypto, Pydantic v2 |
| Status | Not started |

## 1. Purpose

Owns the interview appointment: its data, its encryption and masking of personal data, the **status state machine**, and every TA action on it (create, edit, reschedule, cancel, extend duration, list, calendar, detail, audit trail). It also provides the single serializer (`build_out`) that produces the contract `Appointment` object for the TA, Security (gate) and alerts APIs, so every screen shows the same data.

The module computes `expected_departure_at = interview_at + duration` in the service **and** enforces it with a DB CHECK. It never accepts `expected_departure_at` from a client (BR-06).

## 2. Traceability

| BR | How |
|---|---|
| BR-02 | `POST /appointments` |
| BR-03 | Interviewer columns and validation |
| BR-04 | Interviewee columns, Aadhaar last 4, encryption and masking |
| BR-05 | `interview_at`, `expected_arrival_at` |
| BR-06 | Service-computed departure, DB CHECK, request rejects the field |
| BR-07 | Row is immediately readable by VISIT's "today" query. Event `appointment.created` refreshes open Security screens |
| BR-19 | `PATCH /appointments/{id}` while `scheduled` |
| BR-20 | `POST .../reschedule` and `appointment_schedule_history` |
| BR-21 | `POST .../cancel` with mandatory reason, only while `scheduled` |
| BR-22 | Field lock after check-in. Only `POST .../extend-duration` allowed |
| BR-23 | No per-owner filtering for TA |
| BR-24 | Detail and list include read-only visit status, variances and alert summary |
| BR-29 | DB guard that `completed` requires a departure (trigger is in VISIT, see BE-VISIT-01) |
| BR-35 | Audit actions `appointment.*` |
| techStack | 5.2 state machine, 5.3 time, 6.1 columns, 6.2 encryption, 8.4 roles |
| API-CONTRACT | 2.2 `Appointment`, 3.3 endpoints |

## 3. Dependencies

- Needs: CORE (`core.crypto.EncryptedText`, `core.time`, `core.clock`, `core.pagination`, `core.errors`, `core.events`), MIG, AUTH (`require_role`), USERS (FK `created_by`), AUDIT (`record`), SET (late tolerance for variances).
- Calls at runtime: `visits.service.compute_variances`, `visits.service.get_visit` and `list_corrections`, `alerts.service.on_duration_extended` and `list_for_appointment`, `audit.service.list_for_entity` (see section 12, proposed additions).
- Used by: VISIT (`get_for_update`, `apply_status`, `list_for_ist_date`, `build_out`), ALERT (`apply_status`, `build_out`), REPORT (queries through `service`), RET (purge by `interview_at`).

## 4. Folder contents

```
appointments/
  SPEC.md
  __init__.py
  models.py        # Appointment, AppointmentScheduleHistory
  schemas.py       # AppointmentInput, AppointmentPatch, RescheduleIn, CancelIn, ExtendIn, AppointmentOut, AppointmentDetailOut, ScheduleHistoryOut, list query params
  state.py         # status enum, TRANSITIONS table, can_transition, assert_transition
  validators.py    # phone normalisation, Aadhaar, arrival <= interview, date rules
  repository.py    # list (cursor), calendar, get, get_for_update, history, insert, bulk fetch helpers
  service.py       # create, update, reschedule, cancel, extend_duration, get_detail, list, calendar, build_out, get_for_update, apply_status, list_for_ist_date
  router.py        # /appointments endpoints
  errors.py        # (uses core errors: InvalidState, NotFound, Conflict, ValidationFailed, DurationNotIncreased)
```

Migration: `0005_appointments`.

## 5. Scope

In scope: everything in section 4, plus publishing events `appointment.created|updated|cancelled`.

Out of scope: check-in, check-out and corrections (VISIT). Alert creation (ALERT). The `completed` status guard trigger (VISIT creates it in `0006` because it needs the `visits` table). Reports (REPORT). Any interviewee-facing function (BR-15). Multi-round appointments (one interviewer and one interviewee per row).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-APPT-01 | Migration `0005_appointments` | Enum `appointment_status` (`scheduled`,`checked_in`,`pending_checkout`,`completed`,`cancelled`). Table `appointments`: `id uuid PK`, `interviewer_name text NOT NULL`, `interviewer_emp_id text NOT NULL`, `interviewer_dept/email/phone text NULL`, `interviewee_name text NOT NULL`, `interviewee_phone_enc bytea NOT NULL`, `interviewee_email_enc bytea NOT NULL`, `aadhaar_last4_enc bytea NOT NULL`, `enc_key_version smallint NOT NULL`, `position text NOT NULL`, `interview_at`, `expected_arrival_at`, `expected_departure_at timestamptz NOT NULL`, `duration_min int NOT NULL`, `status appointment_status NOT NULL DEFAULT 'scheduled'`, `cancel_reason text NULL`, `created_by uuid NOT NULL REFERENCES users`, `created_at`, `updated_at`. CHECKs: `ck_appt_duration CHECK (duration_min BETWEEN 5 AND 480)`, `ck_appt_expected_departure CHECK (expected_departure_at = interview_at + duration_min * interval '1 minute')`, `ck_appt_arrival_le_interview CHECK (expected_arrival_at <= interview_at)`, `ck_appt_cancel_reason CHECK ((status = 'cancelled') = (cancel_reason IS NOT NULL AND length(btrim(cancel_reason)) > 0))`. Indexes: `(interview_at)`, `(status, interview_at)`. Table `appointment_schedule_history`: `id bigserial PK`, `appointment_id uuid REFERENCES appointments ON DELETE CASCADE`, `previous_interview_at`, `previous_expected_arrival_at`, `previous_duration_min`, `changed_by uuid`, `changed_at timestamptz DEFAULT now()`, `reason text NULL`. Grants as per tech plan 9.3 (`app_rw` full, `purge_role` DELETE, `readonly_ops` SELECT) | `alembic upgrade head` on empty DB works. Direct SQL inserts that violate each CHECK fail (one test per CHECK). Departure formula cannot be bypassed | MIG-base, USERS | M |
| BE-APPT-02 | SQLAlchemy models | `models.Appointment` and `AppointmentScheduleHistory`. Encrypted attributes use `core.crypto.EncryptedText` mapped to the `*_enc` columns, exposed as `interviewee_phone`, `interviewee_email`, `aadhaar_last4`. `enc_key_version` is set by the type. Relationship to `User` for `created_by` is lazy `raise` (no implicit IO) | Round trip test: write then read returns the plaintext. Raw column bytes are not equal to plaintext. Reading with the wrong key fails loudly | BE-APPT-01, CORE crypto | M |
| BE-APPT-03 | Validators and schemas | `schemas.AppointmentInput` (`extra="forbid"`) exactly as API-CONTRACT 3.3. Rules: names and position trimmed, 1 to 200 chars. `interviewer.employee_id` 1 to 50 chars. Phone normalised by `validators.normalise_phone` (strip spaces, dashes and brackets, keep a leading `+`, require 10 to 15 digits). Email through Pydantic `EmailStr`. `aadhaar_last4` matches `^\d{4}$` and is **never echoed**. Timestamps must be offset-aware (naive rejected). `duration_min` 5 to 480. `expected_arrival_at <= interview_at` **and** same IST calendar date as `interview_at`. A body containing `expected_departure_at` (or any unknown key) fails with `VALIDATION_ERROR`. `AppointmentPatch`: nested partials for `interviewer` and `interviewee`. It rejects `interview_at`, `expected_arrival_at`, `duration_min` with `VALIDATION_ERROR` and the message "Use reschedule to change the schedule". `RescheduleIn`, `CancelIn` (`reason` 1 to 500 after trim), `ExtendIn` (`duration_min` 5 to 480) | Parametrised unit tests for every rule with the exact `fields` key in the error. Aadhaar is not present in any response model (static check on the OpenAPI schema) | CORE | M |
| BE-APPT-04 | State machine `state.py` | `TRANSITIONS`: `scheduled -> {checked_in, cancelled}`, `checked_in -> {completed, pending_checkout}`, `pending_checkout -> {completed, checked_in}`, `completed -> {}`, `cancelled -> {}`. `pending_checkout -> checked_in` is allowed **only** for the system actor and only with reason `extended` (techStack 5.2, 19.3). `can_transition(frm, to)`, `assert_transition(appt, to, *, system=False)` raising `InvalidState` with `details.status = current`. No other module changes `status` directly | Table-driven test covers every (from, to) pair (5 x 5). Illegal pair raises `InvalidState`. A grep test fails if any module other than `appointments.service` assigns `appt.status` | BE-APPT-02 | S |
| BE-APPT-05 | Repository | `get(db, id)`, `get_for_update(db, id)` (`with_for_update()`), `list_page(db, filters, cursor, limit)`, `calendar(db, from_utc, to_utc)`, `list_between(db, start, end, statuses)` (half-open range), `history(db, id)`, plus bulk loaders `visits_by_appointment_ids`, `open_alerts_by_appointment_ids`, `users_by_ids` (these three call the owner modules' services where those exist, otherwise read-only SQL joins documented here). Filters: `date_from`/`date_to` as IST dates converted with `ist_day_range` (`>= start AND < end` on `interview_at`), `status` (one or comma-separated), `q` (case-insensitive substring on `interviewee_name` or `position`, `%` and `_` escaped), `interviewer` (substring on `interviewer_name` or `interviewer_emp_id`). Sort `interview_at DESC, id DESC`. Cursor encodes `(interview_at, id)` | Index use confirmed with `EXPLAIN` in a test on 10k rows for the date and status filters. Cursor pagination returns each row exactly once across pages while rows are inserted between requests. `LIKE` wildcards in `q` are literal | BE-APPT-02 | M |
| BE-APPT-06 | `service.create` | Opens in the caller's transaction: validate, compute `expected_departure_at`, set `status='scheduled'`, `created_by=actor.user_id`, insert, `audit.record(action="appointment.create", entity_type="appointment", entity_id=id, data={"interview_at", "expected_arrival_at", "duration_min"})` (no names, no contact data), `publish_after_commit("appointment.created", {"appointment_id": id})`. Date rule: interview date (IST) must not be earlier than today (IST), see section 12 | `POST` returns `201` with the contract `Appointment`, `status=scheduled`, `aadhaar_masked="XXXX-XXXX-1234"` and no raw last 4. Audit row exists with no PII keys. Event published once, after commit (not on rollback) | BE-APPT-03, BE-APPT-05, AUDIT | M |
| BE-APPT-07 | `service.update` (PATCH) | `get_for_update`, require `status == scheduled` (else `INVALID_STATE`, BR-22). Apply the changed interviewer and interviewee fields. If `aadhaar_last4` is supplied, re-encrypt it. Reject a patch that changes nothing with `VALIDATION_ERROR`. Audit `appointment.update` with `data={"changed_fields": ["interviewee.phone", ...]}` (field **names** only, never values). Set `updated_at`. Event `appointment.updated` | Editing a `checked_in` appointment returns `409 INVALID_STATE` with `details.status`. Editing schedule fields returns `422`. Audit lists names only | BE-APPT-04, BE-APPT-06 | M |
| BE-APPT-08 | `service.reschedule` | Lock row, require `scheduled`. Validate the new schedule with the same rules as create. Insert a history row with the **previous** `interview_at`, `expected_arrival_at`, `duration_min`, `changed_by`, `reason`. Update values and recompute `expected_departure_at`. Reject a no-op with `VALIDATION_ERROR`. Audit `appointment.reschedule` with `data={"old": {...times, duration}, "new": {...}}` (reason text is not copied, only `reason_len`). Event `appointment.updated` | History row written in the same transaction. Two reschedules give two history rows in order. Rescheduling to another date moves the appointment out of "today" for Security (verified with VISIT's today query) | BE-APPT-06 | M |
| BE-APPT-09 | `service.cancel` | Lock row, require `scheduled` else `INVALID_STATE` (BR-21; cancel after check-in is blocked, techStack 2 decision). Set `status=cancelled`, `cancel_reason`. Audit `appointment.cancel` with `data={"reason_len": n}` (the text stays in `appointments.cancel_reason` which is purged at 1 year). Event `appointment.cancelled` | Reason missing or blank gives `422`. Cancelled rows disappear from `GET /gate/today` but stay in `GET /appointments` | BE-APPT-04, BE-APPT-06 | S |
| BE-APPT-10 | `service.extend_duration` | Lock row, require `checked_in` or `pending_checkout` (else `INVALID_STATE`). `new <= current` gives `422 DURATION_NOT_INCREASED`. Update `duration_min` and `expected_departure_at`. Then call `alerts.service.on_duration_extended(db, appt)` in the same transaction (ALERT applies the status and alert rules of techStack 5.2). Audit `appointment.extend_duration` with `data={"old_duration_min", "new_duration_min", "old_expected_departure_at", "new_expected_departure_at"}`. Event `appointment.updated` | Extending a `scheduled` or `completed` appointment is `409 INVALID_STATE`. Extending by 30 min moves `expected_departure_at` by 30 min and the DB CHECK still holds. A `pending_checkout` appointment whose new trigger is in the future goes back to `checked_in` (test with `FrozenClock`, shared with ALERT) | BE-APPT-04, ALERT BE-ALERT-05 | M |
| BE-APPT-11 | `build_out` serializer | `build_out(db, appts, *, with_alert=True) -> list[AppointmentOut]`. Uses **batched** queries: one for visits, one for open alerts (states `open`, `acknowledged`, `unresolved`), one for users (`created_by`, recorders, acknowledger). Late tolerance read once through `settings.service.get_late_tolerance_min`. Variances come from `visits.service.compute_variances`. `aadhaar_masked` is built as `XXXX-XXXX-` plus the last 4 and is the only form returned. `AppointmentDetailOut` adds `schedule_history`, `corrections` (`visits.service.list_corrections`) and `alerts` (`alerts.service.list_for_appointment`). `with_alert=False` is used by ALERT to avoid recursion | For a page of 50 appointments the number of SQL statements is constant (asserted with a query counter, at most 6). No response ever contains a raw 4-digit field. JSON matches the OpenAPI schema | BE-APPT-05, VISIT BE-VISIT-03 | M |
| BE-APPT-12 | Router: create, read, patch, reschedule, cancel, extend | `router.py` with `prefix="/appointments"`. All routes `require_role("ta")` and CSRF on unsafe methods. Status codes and bodies as API-CONTRACT 3.3 | Every route is in the RBAC matrix test. OpenAPI snapshot updated | BE-APPT-06..10 | M |
| BE-APPT-13 | List, calendar, detail and audit endpoints | `GET /appointments` (filters and cursor from BE-APPT-05, `limit` default 50, max 100). `GET /appointments/calendar?from&to` (dates, max 42 days inclusive else `VALIDATION_ERROR`, includes every status, ordered `interview_at ASC`, hard cap 500 items). `GET /appointments/{id}` returns `AppointmentDetailOut`. `GET /appointments/{id}/audit` returns `Page<AuditEntry>` for this appointment: entries with `entity_type='appointment'` and `entity_id=id` plus alert entries whose `data.appointment_id=id` (through `audit.service.list_for_entity`, see section 12). Unknown id is `404 NOT_FOUND` | A TA sees appointments created by another TA (BR-23). Detail shows read-only visit status, delay and history (BR-24). Calendar range of 43 days is rejected | BE-APPT-11, AUDIT | M |
| BE-APPT-14 | Internal service API for other modules | Implement and document `get_for_update(db, id)`, `apply_status(db, appt, to, *, actor, system=False)` (calls `state.assert_transition`, sets `updated_at`), `list_for_ist_date(db, d, *, statuses=None)`. `apply_status` never commits | VISIT and ALERT use only these functions. Unit tests with a stub caller | BE-APPT-04, BE-APPT-05 | S |
| BE-APPT-15 | Tests | Section 10 | All cases pass. `service.py` and `state.py` coverage 80% or higher | all above, TEST fixtures | L |

## 7. Interfaces

HTTP: API-CONTRACT 3.3 (`/appointments`, `/appointments/calendar`, `/appointments/{id}`, `PATCH`, `/reschedule`, `/cancel`, `/extend-duration`, `/audit`).

Python (as in MODULE-INTERFACES):

```python
async def get_for_update(db, appointment_id) -> Appointment            # raises NotFound
async def build_out(db, appts, *, with_alert=True) -> list[AppointmentOut]
async def list_for_ist_date(db, d: date, *, statuses=None) -> list[Appointment]
async def apply_status(db, appt, to: AppointmentStatus, *, actor, system: bool = False) -> None
async def extend_duration(db, *, appointment_id, duration_min, actor) -> Appointment
```

`state.can_transition(frm, to)`, `state.assert_transition(appt, to, *, system=False)`.

Events published (IDs only): `appointment.created`, `appointment.updated`, `appointment.cancelled`.

## 8. Rules, validation and edge cases

State and lock rules

- Every transition and every edit starts with `SELECT ... FOR UPDATE` on the appointment row. Lock order across modules is always **appointment, then visit, then alert**.
- Field lock (BR-22): while `scheduled` everything except the schedule is editable through `PATCH`, and the schedule through `reschedule`. After `checked_in` only `extend-duration` is allowed. `completed` and `cancelled` are immutable.
- A cancelled appointment cannot be reactivated. TA creates a new one.

Time

- `interview_at`, `expected_arrival_at` are stored UTC. The appointment date is `ist_date(interview_at)`. Expected arrival must be on that same IST date and not after `interview_at`.
- Expected departure may fall on the next IST day (a late interview). That is allowed.
- Filters by date always use `ist_day_range` half-open ranges.

Data

- Interviewee name stays plaintext (Security searches it). Phone, email, Aadhaar last 4 are encrypted (techStack 6.2). Interviewer data is plaintext (employee data, not interviewee data).
- Stored phone is the normalised form. The same normalisation is used by VISIT's search.
- IDs are UUIDv4 (non-guessable).
- Optimistic concurrency: the contract has no version field or `If-Match`, so two TAs editing the same appointment is last-write-wins inside the row lock. The audit trail records both.

Errors used (all from the contract): `VALIDATION_ERROR`, `NOT_FOUND`, `INVALID_STATE`, `DURATION_NOT_INCREASED`, `FORBIDDEN`, `UNAUTHENTICATED`, `CSRF_FAILED`.

## 9. Security, privacy and audit

- Roles: TA only for all endpoints in this module. Security reads appointments only through `/gate/*` (VISIT), which reuses `build_out`.
- PII: phone, email, Aadhaar last 4 encrypted at rest, never logged, never in audit `data`, Celery args, Redis payloads or error messages. Validation errors must not echo the submitted Aadhaar value.
- Audit actions: `appointment.create`, `appointment.update`, `appointment.reschedule`, `appointment.cancel`, `appointment.extend_duration`. `data` holds times, durations, field names and `reason_len` only. Free text (reason) is stored only in the entity table, so the 1-year purge removes it and the immutable audit chain never needs redaction (see section 12).
- Free-text `reason` fields are documented as "do not enter personal details" in the OpenAPI description (the frontend shows the hint).

## 10. Testing requirements

Unit
- `state`: all 25 (from, to) pairs. System-only `pending_checkout -> checked_in`.
- Validators: phone normalisation (`+91 98765-43210`, `(022) 1234 5678`, too short, letters), Aadhaar (`1234` ok, `123`, `12345`, `12a4`), arrival after interview, arrival on another IST date, duration 4, 5, 480, 481, naive timestamp, `expected_departure_at` present in body.
- Departure calculation across midnight and across the DST-free IST offset.
- Masking: `aadhaar_masked` format.

Integration (real Postgres, Redis)
- Each DB CHECK rejects a direct invalid insert.
- Create, edit, reschedule, cancel, extend happy paths with audit rows and events asserted (events only after commit, none on rollback).
- Edit, reschedule, cancel on `checked_in` and `completed` give `409 INVALID_STATE`.
- Reschedule writes a history row with the previous values.
- Extend: not increased gives `DURATION_NOT_INCREASED`. Extension on `pending_checkout` with trigger in the future restores `checked_in` (with ALERT).
- Concurrency: two simultaneous reschedules and a simultaneous cancel plus reschedule end in one consistent state with no deadlock.
- List: each filter, combined filters, wildcard escaping, cursor stability while inserting, IST day boundaries at 23:59 and 00:00 IST.
- `build_out` query count constant for 1, 10 and 100 rows.
- RBAC: Security and anonymous on every route (matrix test).
- PII: grep audit `data`, application logs and Redis payloads for the test phone, email and Aadhaar value. None present.
- Encrypted columns: bytes in the table differ from plaintext. Key rotation test with `enc_key_version`.

## 11. Definition of Done

- [ ] All tasks merged with acceptance criteria ticked.
- [ ] Global DoD from [BE/SPEC.md](../../SPEC.md) section 7.
- [ ] No module outside `appointments.service` assigns `appointment.status` (grep test).
- [ ] No raw Aadhaar digits in any response model or log.
- [ ] `0005_appointments` reviewed by the MIG owner.

## 12. Open items and assumptions

- **Date rule on create and reschedule.** Assumed: interview date (IST) must not be before today (IST). The contract does not say. Confirm with TA (BRD does not state).
- **Same-date arrival.** Assumed: expected arrival must be on the interview's IST date (BR-09 allows check-in only on the appointment date). The contract states only `expected_arrival_at <= interview_at`.
- **PATCH versus schedule fields.** The contract says `PATCH` accepts "any `AppointmentInput` fields" and also "does not change interview time or arrival". Resolved here: `PATCH` rejects `interview_at`, `expected_arrival_at` and `duration_min`, and the schedule (including duration before check-in) changes only through `reschedule`. Confirm and clarify the contract text.
- **Duration CHECK.** Tech plan says `duration_min > 0`. This spec uses 5 to 480 to match the contract.
- **Back transition.** BRD 4.6 lists `Pending Checkout` next state only as Completed. The tech plan (5.2, 19.3) adds `pending_checkout -> checked_in` on duration extension. Implemented as system-only. Pending confirmation (techStack 19.3).
- **Free text and the audit chain.** techStack 9.2 proposes copying reasons into audit `data` and redacting at purge. The audit table is immutable and hash-chained, so redaction would break the chain. This spec keeps free text out of audit and stores only `reason_len`. Needs InfoSec confirmation (techStack 19.6 #1) and an AUDIT decision.
- **Proposed additions to MODULE-INTERFACES** (not in the file today): `audit.service.list_for_entity(db, entity_type, entity_id, *, cursor, limit)` and the convention for which `entity_type` and `entity_id` visit and alert actions use (this spec assumes `visit.*` rows use `entity_type="appointment"` and `entity_id=appointment_id`, and `alert.*` rows carry `data.appointment_id`); `visits.service.list_corrections(db, appointment_id)`; `alerts.service.list_for_appointment(db, appointment_id)`; async versus sync: all service functions here are async and take an `AsyncSession`.
- Calendar endpoint: the contract allows `limit` up to 500 for the calendar but gives no `limit` parameter and no pagination. This spec caps the result at 500 items and logs a warning if truncated.
- No cross-appointment duplicate detection (same interviewee, same time). Not required by the BRD.
