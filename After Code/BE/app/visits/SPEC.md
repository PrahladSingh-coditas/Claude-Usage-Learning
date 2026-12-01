# Visits / Gate (BE/app/visits/)

| Item | Detail |
|---|---|
| Module ID | VISIT |
| Path | BE/app/visits/ |
| Layer | Backend |
| Roadmap phase | 3 |
| Suggested skills | FastAPI, SQLAlchemy 2.0 (async), Postgres locking and triggers, time zone handling |
| Status | Not started |

## 1. Purpose

Everything the Security team does at the gate: see today's appointments, verify an interviewee, **check in**, **check out**, see who is **currently inside**, and **correct** a wrongly recorded arrival or departure. It owns the `visits` and `time_corrections` tables and the pure functions that derive arrival delay and departure variance.

Core principle (techStack 1 and 5.3): the **server decides the time**. The client never sends a timestamp for check-in or check-out. Derived values (On time, Late by X min, Early by X min) are computed on read and never stored, so corrections cannot leave them inconsistent.

## 2. Traceability

| BR | How |
|---|---|
| BR-07 | `GET /gate/today` reads the same table TA writes |
| BR-25 | Today's list with status and search by name or phone |
| BR-08 | Verification view `GET /gate/appointments/{id}` shows details and the masked Aadhaar |
| BR-09 | Check-in only when the IST date equals the appointment date, early same-day allowed |
| BR-10 | `compute_variances` arrival result |
| BR-11 | Check-out with server timestamp |
| BR-26 | `compute_variances` departure result |
| BR-27 | `GET /gate/inside` |
| BR-28 | Corrections with mandatory reason, original and corrected value kept |
| BR-29 | Status becomes `completed` only after a departure exists (service plus DB trigger) |
| BR-31 | Check-out clears the alert (through ALERT) |
| BR-35 | `visit.verify_view`, `visit.check_in`, `visit.check_out`, `visit.correction` |
| techStack | 5.2, 5.3, 6.1 (`visits`, `time_corrections`), 6.2 (phone search), 11.1 |
| API-CONTRACT | 2.2 `Variance`, `VisitSummary`, 3.4 endpoints, 4 events |

## 3. Dependencies

- Needs: CORE (`clock`, `time`, `events`, `errors`), AUTH, AUDIT, SET (`get_late_tolerance_min`), APPT (`get_for_update`, `apply_status`, `list_for_ist_date`, `build_out`, state machine), ALERT (`clear_for_appointment`, `add_remarks`, `get_active_for_appointment`).
- Used by: APPT (`compute_variances`, `get_visit`, `list_corrections`), ALERT (`get_visit`), REPORT (`get_visit`, variances), RET (cascade delete).

## 4. Folder contents

```
visits/
  SPEC.md
  __init__.py
  models.py        # Visit, TimeCorrection
  schemas.py       # CheckOutIn, CorrectionIn, CorrectionOut, GateTodayOut, InsideItemOut
  variance.py      # compute_variances (pure) and helpers
  search.py        # normalise_query, match_name, match_phone (pure)
  repository.py    # insert_visit, get_visit, update_departure, list_open_visits, corrections
  service.py       # check_in, check_out, correct_time, get_visit, list_inside, gate_today, verify_view, list_corrections, compute_variances (re-export)
  router.py        # /gate endpoints
```

Migration: `0006_visits`.

## 5. Scope

In scope: sections above plus the DB guard trigger on `appointments.status`.

Out of scope: creating or editing appointments (APPT). Alert creation, acknowledgement and remarks storage (ALERT). Reports (REPORT). Walk-in registration (out of scope for the release, BRD 2.3). Reversing an accidental check-out (not in the BRD, see section 12).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-VISIT-01 | Migration `0006_visits` | Table `visits`: `appointment_id uuid PRIMARY KEY REFERENCES appointments(id) ON DELETE CASCADE` (one visit per appointment, this is the uniqueness guard), `actual_arrival_at timestamptz NOT NULL`, `arrival_recorded_by uuid NOT NULL REFERENCES users`, `actual_departure_at timestamptz NULL`, `departure_recorded_by uuid NULL REFERENCES users`, `created_at`, `updated_at`. CHECKs: `actual_departure_at IS NULL OR actual_departure_at >= actual_arrival_at`, `(actual_departure_at IS NULL) = (departure_recorded_by IS NULL)`. Partial index `CREATE INDEX ix_visits_open ON visits (appointment_id) WHERE actual_departure_at IS NULL`. Table `time_corrections`: `id uuid PK`, `visit_id uuid NOT NULL REFERENCES visits(appointment_id) ON DELETE CASCADE`, `field text NOT NULL CHECK (field IN ('arrival','departure'))`, `old_value timestamptz NOT NULL`, `new_value timestamptz NOT NULL`, `reason text NOT NULL CHECK (length(btrim(reason)) > 0)`, `corrected_by uuid NOT NULL`, `corrected_at timestamptz NOT NULL DEFAULT now()`; index `(visit_id, corrected_at)`. **Trigger** `appointments_status_guard` (BEFORE UPDATE OF status ON appointments): `NEW.status IN ('checked_in','pending_checkout')` requires a visit row; `NEW.status = 'completed'` requires a visit with `actual_departure_at IS NOT NULL`; a visit row may not exist for `scheduled` or `cancelled` (raise `check_violation`). Grants per tech plan 9.3 | Migration runs. Each CHECK and the trigger has a failing-case test using raw SQL. Updating status to `completed` with no departure fails at the DB | APPT-01, MIG-base | M |
| BE-VISIT-02 | Models and repository | `models.Visit`, `TimeCorrection`. Repository: `insert_visit` (raises `AlreadyExists` on `IntegrityError`), `get_visit(db, appointment_id)`, `get_visits_by_ids(db, ids)` (batched, for `build_out`), `set_departure(db, visit, at, by)`, `update_arrival(db, visit, at)`, `open_visits(db)` joined to appointments, `insert_correction`, `list_corrections(db, appointment_id)` ordered by `corrected_at` | Repository has no commits. Batched fetch returns a dict keyed by appointment id | BE-VISIT-01 | S |
| BE-VISIT-03 | Variance function (pure) | `variance.compute_variances(appt, visit, *, late_tolerance_min) -> tuple[Variance \| None, Variance \| None]`. Algorithm in section 8. Returns `(None, None)` when `visit is None`. Returns `(arrival, None)` while no departure. Pure: no DB, no clock | Table-driven test (section 10) passes. 100% branch coverage of `variance.py` | CORE | S |
| BE-VISIT-04 | Check-in | `service.check_in(db, *, appointment_id, actor, clock=None) -> Appointment`. Steps: `appointments.service.get_for_update`. Status must be `scheduled`: `checked_in` or `pending_checkout` give `409 ALREADY_CHECKED_IN`, `completed` or `cancelled` give `409 INVALID_STATE`. `ist_date(clock.now()) == ist_date(appt.interview_at)` else `409 CHECKIN_WRONG_DATE` with `details = {appointment_date, today}`. No restriction on time of day (early same-day arrival allowed). Insert visit with `actual_arrival_at = clock.now()` (server time), `arrival_recorded_by = actor.user_id`. `appointments.service.apply_status(..., to="checked_in", actor=actor)`. `audit.record(action="visit.check_in", entity_type="appointment", entity_id=appointment_id, data={"actual_arrival_at": ...})`. `publish_after_commit("visit.updated", {"appointment_id": id})`. Router `POST /gate/appointments/{id}/check-in` returns `build_out` of the appointment | Check-in on the day returns `200` with `status=checked_in` and `arrival_variance`. Day before or after gives `CHECKIN_WRONG_DATE`. 20 simultaneous requests produce exactly one visit and 19 `ALREADY_CHECKED_IN`. A body with a timestamp is rejected (`extra=forbid`) | BE-VISIT-02, BE-VISIT-03, APPT-14, AUDIT | M |
| BE-VISIT-05 | Check-out | `service.check_out(db, *, appointment_id, actor, remarks=None, clock=None)`. Lock the appointment. Status must be `checked_in` or `pending_checkout`: `completed` gives `409 ALREADY_CHECKED_OUT`, `scheduled` or `cancelled` give `409 INVALID_STATE`. Date is **not** restricted (an overnight visit must be closable). If an active alert exists and `remarks` was sent, call `alerts.service.add_remarks(...)` first (same transaction). Set `actual_departure_at = max(clock.now(), actual_arrival_at)`, `departure_recorded_by`. `apply_status(..., to="completed")`. Then `alerts.service.clear_for_appointment(db, appointment_id, reason="checked_out", actor=actor)`. Audit `visit.check_out` with `data={"actual_departure_at": ...}`. Event `visit.updated`. If no active alert exists the `remarks` are not stored (section 12) | Check-out of an alerting visit returns `completed` and the alert is `cleared` with `clear_reason=checked_out`, pending deliveries `cancelled`. Second check-out gives `ALREADY_CHECKED_OUT`. `departure_variance` is present in the response | BE-VISIT-04, ALERT BE-ALERT-05 | M |
| BE-VISIT-06 | Gate "today" list and search | `service.gate_today(db, *, q, status, clock=None) -> (items, server_time)`. Take `ist_day_range(ist_today(clock))`, call `appointments.service.list_for_ist_date`, drop `cancelled`, run `build_out`, **then** filter in memory (phone is encrypted, techStack 6.2). `search.py`: lower-case and trim `q`; if `q` after stripping spaces, dashes and `+` is all digits then match as phone (`endswith` or substring of the normalised stored digits, minimum 3 digits), otherwise match as name (case-insensitive substring on `interviewee_name`). `status` filter (one or comma-separated `AppointmentStatus` values). Sort `expected_arrival_at ASC, id ASC`. Return `server_time` for the client clock. `GET /gate/today?q&status` | Search `ram` finds "Ramesh Kumar". Search `9876` and `+91 98765 43210` find the same row. Cancelled never returned. Yesterday's and tomorrow's appointments never returned. 200 appointments return under 300 ms in the perf test | APPT-11, APPT-14 | M |
| BE-VISIT-07 | Verification view | `service.verify_view(db, appointment_id, actor, clock=None)` returns the `Appointment` for the gate. Allowed when the appointment is dated today (IST) **or** has an open visit (so an overnight or unresolved visit can be opened). `cancelled` and other dates give `404 NOT_FOUND`. Writes audit `visit.verify_view` (`data={}`) on every call. Router `GET /gate/appointments/{id}` | The masked Aadhaar is `XXXX-XXXX-1234`. Each call adds exactly one audit row. A TA calling it gets `403` | BE-VISIT-06 | S |
| BE-VISIT-08 | Currently inside | `service.list_inside(db, clock=None) -> list[tuple[Appointment, int]]`. Query appointments joined to visits `WHERE visits.actual_departure_at IS NULL AND appointments.status IN ('checked_in','pending_checkout')` using `ix_visits_open`. `minutes_inside = floor((now - actual_arrival_at) / 60s)`, never negative. Sort by `actual_arrival_at ASC` (longest inside first). Router `GET /gate/inside` returns `items` and `server_time` | Includes visits from previous days that were never closed. A visit disappears immediately after check-out. Query plan uses the partial index | BE-VISIT-04 | S |
| BE-VISIT-09 | Time corrections | `service.correct_time(db, *, appointment_id, field, new_value, reason, actor, clock=None)`. Rules in section 8. Insert `time_corrections` (old and new value, reason, user, `corrected_at = clock.now()`), update the visit, audit `visit.correction` with `data={"field", "old_value", "new_value", "reason_len"}`, event `visit.updated`. `service.list_corrections(db, appointment_id)`. Routes `POST /gate/appointments/{id}/corrections` (returns `build_out`) and `GET /gate/appointments/{id}/corrections` | Missing or blank reason gives `422`. Each invalid-value rule in section 8 has a failing test. After a correction the arrival variance changes accordingly and `was_corrected=true` | BE-VISIT-05 | M |
| BE-VISIT-10 | Schemas and router wiring | `schemas.CheckOutIn` (`remarks: str \| None`, 1 to 1000), `CorrectionIn` (`field`, `new_value` offset-aware, `reason` 1 to 500), `GateTodayOut`, `InsideItemOut` (`Appointment` plus `minutes_inside`), all `extra="forbid"`. Router `prefix="/gate"`, `require_role("security")` on every route, CSRF on unsafe methods. Error mapping to contract codes | Routes match API-CONTRACT 3.4 exactly. TA and anonymous callers are rejected on every route. OpenAPI snapshot updated | BE-VISIT-04..09 | S |
| BE-VISIT-11 | `build_out` integration | Provide `get_visits_by_ids` and the `VisitSummary` builder (`was_corrected` computed with `EXISTS (select 1 from time_corrections ...)`, batched) for APPT's serializer | `VisitSummary` shape matches API-CONTRACT 2.2. `was_corrected` false until a correction exists | BE-VISIT-02, APPT-11 | S |
| BE-VISIT-12 | Tests | Section 10 | All cases pass. `service.py` and `variance.py` coverage 80% or higher (`variance.py` 100%) | all above, TEST fixtures | L |

## 7. Interfaces

HTTP: API-CONTRACT 3.4 (`/gate/today`, `/gate/appointments/{id}`, `/check-in`, `/check-out`, `/gate/inside`, `/corrections` POST and GET).

Python (as in MODULE-INTERFACES, with an optional `clock` argument added for testing):

```python
async def check_in(db, *, appointment_id, actor, clock: Clock | None = None) -> Appointment
async def check_out(db, *, appointment_id, actor, remarks: str | None = None, clock: Clock | None = None) -> Appointment
async def correct_time(db, *, appointment_id, field, new_value, reason, actor, clock=None) -> Appointment
def compute_variances(appt, visit, *, late_tolerance_min) -> tuple[Variance | None, Variance | None]
async def list_inside(db, clock=None) -> list[tuple[Appointment, int]]
async def get_visit(db, appointment_id) -> Visit | None
async def list_corrections(db, appointment_id) -> list[Correction]
```

Events: `visit.updated` on check-in, check-out and correction (payload `{"appointment_id"}`).

## 8. Rules, validation and edge cases

**Server time.** `clock.now()` (UTC, aware) is the only source of check-in and check-out timestamps. In production the clock is `SystemClock` on the single VM that also hosts Postgres, so app and DB clocks are the same. `chrony` keeps it correct (techStack 12.7).

**Check-in date rule (BR-09).** `ist_date(now) == ist_date(interview_at)`. Early arrival the same day is allowed. There is no earliest time and no latest time within the day.

**Variance algorithm** (`variance.py`):

```
delta_s   = (actual - expected).total_seconds()
minutes   = floor(abs(delta_s) / 60)
if minutes == 0:                         -> on_time, 0
elif delta_s > 0:
    arrival:   minutes <= late_tolerance_min ? on_time, 0 : late, minutes
    departure: late, minutes                                   # no tolerance for departure
else:                                    -> early, minutes
```

- Arrival compares `actual_arrival_at` with `expected_arrival_at`. Departure compares `actual_departure_at` with `expected_departure_at` (BR-26).
- `late_tolerance_min` applies to **late arrival only** (techStack 2, 5.3). `minutes` is whole minutes, truncated. 59 seconds late is `on_time`.
- The reported `minutes` for a late arrival is the full lateness, not lateness minus tolerance.

**Correction rules (BR-28).**
1. `reason` is mandatory (trimmed, 1 to 500 chars).
2. `new_value` must differ from the current value (`VALIDATION_ERROR`).
3. A visit must exist (`404 NOT_FOUND` if the appointment has none). Appointments in `scheduled` or `cancelled` have none.
4. `field = arrival`: `new_value <= now`; `new_value <= actual_departure_at` when a departure exists; the IST date of `new_value` must equal the appointment's IST date (BR-09 spirit). Allowed before and after check-out.
5. `field = departure`: a departure must already exist (otherwise `409 INVALID_STATE`, use check-out); `new_value >= actual_arrival_at`; `new_value <= now`.
6. A correction never changes the appointment status and never creates or clears an alert. (A departure correction applies to an already completed visit.)
7. Every correction row keeps the old value, so the original recorded time is never lost. `visit.actual_*` holds the latest value.
8. Multiple corrections are allowed and listed in order.

**Concurrency.** Order of locks is appointment, then visit. Check-in relies on both the row lock and the visit primary key. Check-out relies on the row lock and the `status` check. Two desks clicking at once get one success and one `ALREADY_*` error.

**Gate search.** The search runs over **today's** appointments only. No cross-date phone search is offered to Security (techStack 6.2). The query string is never logged.

**Overnight visits.** `GET /gate/today` shows only today's appointments, so a visit left over from a previous day appears in `GET /gate/inside` and in alerts, and can be checked out from there.

## 9. Security, privacy and audit

- All routes: Security role only (TA gets `403 FORBIDDEN`). CSRF on `POST`.
- The verification view returns decrypted phone and email plus the masked Aadhaar. It is audited on every read.
- Audit actions: `visit.verify_view`, `visit.check_in`, `visit.check_out`, `visit.correction`. `data` holds timestamps and field names only. `reason` text is stored in `time_corrections.reason` (purged with the appointment) and only `reason_len` is written to audit. Check-out `remarks` go to ALERT's `remarks` column, never to audit.
- No timestamp is accepted from the client except `new_value` in a correction.
- Search text and decrypted values are never logged.

## 10. Testing requirements

Unit
- `compute_variances` table (arrival, tolerance 0 and tolerance 10):

| expected | actual | tolerance | result |
|---|---|---|---|
| 10:00:00 | 10:00:00 | 0 | on_time 0 |
| 10:00:00 | 10:00:59 | 0 | on_time 0 |
| 10:00:00 | 10:01:00 | 0 | late 1 |
| 10:00:00 | 10:12:30 | 0 | late 12 |
| 10:00:00 | 10:10:00 | 10 | on_time 0 |
| 10:00:00 | 10:11:00 | 10 | late 11 |
| 10:00:00 | 09:55:00 | 10 | early 5 |
| 10:00:00 | 09:59:30 | 0 | on_time 0 |

  plus departure cases (no tolerance), `visit=None`, no departure, and crossing midnight.
- `search`: name match, phone with spaces, dashes and `+91`, digits shorter than 3 (treated as name), case folding, empty `q`.
- Correction rule validators (each of rules 1 to 5, one failing case each).

Integration (real Postgres)
- Check-in: on the day, a day earlier (`CHECKIN_WRONG_DATE`), a day later, at 23:59:59 IST and 00:00:00 IST boundaries (`FrozenClock`), early arrival 3 hours before.
- Check-in twice, 20 concurrent check-ins (one winner), concurrent check-in and cancel (one winner, no deadlock).
- Check-out: normal, `pending_checkout` with an open alert (alert cleared, deliveries cancelled), twice (`ALREADY_CHECKED_OUT`), on `scheduled` (`INVALID_STATE`), next day (allowed).
- DB trigger: raw `UPDATE appointments SET status='completed'` without departure fails.
- Corrections: arrival and departure, all rule failures, multiple corrections, `was_corrected`, audit holds old and new and no free text.
- `/gate/today`: excludes cancelled and other days, search cases, sort order, `server_time` present.
- `/gate/inside`: includes yesterday's open visit, `minutes_inside`.
- RBAC matrix for every `/gate` route. Verify-view audit row count.
- PII grep over logs, audit and Redis after a full flow.

## 11. Definition of Done

- [ ] All tasks merged with acceptance criteria ticked.
- [ ] Global DoD from [BE/SPEC.md](../../SPEC.md) section 7.
- [ ] `0006_visits` migration and trigger reviewed by the MIG owner.
- [ ] `variance.py` has 100% branch coverage.
- [ ] Core journey integration test (TEST BE-TEST-12) passes through this module.

## 12. Open items and assumptions

- **Check-out `remarks` with no active alert.** The contract lets `check-out` take `remarks` but only alerts have a remarks column. Implemented: remarks are stored through ALERT when an active alert exists, otherwise ignored. Contract gap: confirm whether remarks should be rejected or stored on the visit.
- **Verification view and overnight visits.** The contract says `GET /gate/appointments/{id}` is "only for appointments dated today". That would block opening a leftover (overnight) visit from the alerts screen. Assumption: allowed when dated today **or** the visit is open.
- **Arrival correction date rule** (corrected arrival must stay on the appointment date) is an assumption, not in the BRD.
- **Reversing an accidental check-out** is not covered by BR-28 (it corrects a time, it does not reopen a visit). Not implemented. Confirm with Security (BRD open item area, process).
- Late tolerance applies to arrival only. Departure uses no tolerance. Contract states the same.
- Minutes are truncated, not rounded.
- Early-departure flag: none, only "Early by X min" (BRD open item #9, techStack 2).
- Same-day reschedule or cancel after check-in is blocked (BRD open item #10, techStack 2 decision).
- Proposed additions to MODULE-INTERFACES: `list_corrections`, optional `clock` argument, async signatures, and `alerts.service.get_active_for_appointment`.
