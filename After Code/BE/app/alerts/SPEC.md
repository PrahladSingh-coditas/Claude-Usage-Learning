# Alerts (BE/app/alerts/)

| Item | Detail |
|---|---|
| Module ID | ALERT |
| Path | BE/app/alerts/ |
| Layer | Backend |
| Roadmap phase | 4 |
| Suggested skills | Celery + beat, Postgres row locking and `SKIP LOCKED`, SSE with Redis pub/sub, Prometheus |
| Status | Not started |

## 1. Purpose

The **missed-checkout alert engine**. It scans checked-in visits without a departure, raises an alert when `now >= expected departure + grace`, repeats it at a fixed interval, hands delivery to NOTIF, pushes real-time events to the Security screen over SSE, lets Security acknowledge and add remarks, and clears the alert when the departure is recorded. It also watches itself (dead-man's switch) so that a stopped monitor is noticed.

This is the highest-risk module: the whole business objective "no untracked departures" depends on it. Design rules from techStack 1 and 7: the alert state lives in the database, the scan is idempotent and catches up after a missed tick, and the monitor is itself monitored.

## 2. Traceability

| BR | How |
|---|---|
| BR-12 | `scan_overdue` monitors checked-in visits with no departure |
| BR-13 | Alert after `expected_departure + grace`, in-app (SSE) and SMS/WhatsApp (NOTIF) |
| BR-14 | Acknowledge, remarks, record departure (check-out in VISIT) |
| BR-30 | Repeat every `alert_repeat_min` until departure recorded. Defaults 15 and 15 |
| BR-31 | Acknowledge logs user and time. Departure clears the alert |
| BR-32 | Scan only sees checked-in visits, so no-shows, cancelled and completed never alert |
| BRD 8 | Alert rules table |
| BRD 9 | Alert within 1 minute of trigger (target), failed sends visible |
| techStack | 5.2 (duration extension), 7.1 to 7.7, 13 (observability) |
| API-CONTRACT | 2.2 `AlertSummary`, 3.5, 4 (SSE) |

## 3. Dependencies

- Needs: CORE (`clock`, `events`, `metrics`, `db`), WORKER (Celery app, beat, worker metrics exporter), SET (`get_alert_settings_sync`), APPT (`apply_status`, `get_for_update`, `build_out`), VISIT (`get_visit`), NOTIF (`enqueue_for_alert`, `cancel_pending_for_alert`, deliveries for read), AUDIT, AUTH (`require_role`, session check for SSE), Redis.
- Used by: VISIT (`clear_for_appointment`, `add_remarks`, `get_active_for_appointment`), APPT (`on_duration_extended`, `list_for_appointment`), REPORT (alert info optional), FE alerts screen.

## 4. Folder contents

```
alerts/
  SPEC.md
  __init__.py
  models.py        # Alert
  schemas.py       # AlertOut, AlertSummaryOut, RemarksIn, list query params
  repository.py    # alert queries, overdue candidate query, lock helpers
  service.py       # scan_overdue, clear_for_appointment, on_duration_extended, acknowledge, add_remarks, list/get, mark_unresolved, minutes_overdue
  tasks.py         # scan_overdue_task (Celery)
  sse.py           # event stream generator, Redis subscriber
  router.py        # GET /alerts, GET /alerts/{id}, POST acknowledge, POST remarks, GET /stream/alerts
  metrics.py       # metric objects (names fixed here)
  monitoring/
    alert-rules.yml   # Prometheus rules handed to DevOps (deploy/prometheus/rules)
```

Migration: `0007_alerts_notifications` (alerts table here, `notification_deliveries` by NOTIF, see section 12).

## 5. Scope

In scope: alerts table and state machine, scan, repeat, unresolved handling, clear, extension handling, acknowledge, remarks, read endpoints, SSE endpoint, metrics and Prometheus rule definitions.

Out of scope: sending messages and provider logic (NOTIF). Check-out itself (VISIT). The alert banner UI (FE). Alerts for no-shows (BR-32, out of scope for the release). Escalation chains and paging (not in the BRD).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-ALERT-01 | Migration `0007_alerts_notifications` (alerts part) | Enum `alert_state` (`open`,`acknowledged`,`cleared`,`unresolved`) and `alert_clear_reason` (`checked_out`,`extended`,`cancelled`). Table `alerts`: `id uuid PK`, `appointment_id uuid NOT NULL REFERENCES appointments ON DELETE CASCADE`, `state alert_state NOT NULL DEFAULT 'open'`, `first_raised_at timestamptz NOT NULL`, `last_sent_at timestamptz NULL`, `next_due_at timestamptz NULL`, `repeat_count int NOT NULL DEFAULT 0`, `acknowledged_by uuid NULL REFERENCES users`, `acknowledged_at timestamptz NULL`, `remarks text NULL`, `unresolved_at timestamptz NULL`, `cleared_at timestamptz NULL`, `clear_reason alert_clear_reason NULL`. CHECKs: `(acknowledged_by IS NULL) = (acknowledged_at IS NULL)`, `(state = 'cleared') = (cleared_at IS NOT NULL AND clear_reason IS NOT NULL)`, `repeat_count >= 0`, `(state <> 'unresolved') OR (unresolved_at IS NOT NULL)`. **Partial unique index** `ux_alerts_one_active ON alerts (appointment_id) WHERE state <> 'cleared'`. Index `ix_alerts_due ON alerts (next_due_at) WHERE state IN ('open','acknowledged')`, `ix_alerts_raised (first_raised_at DESC, id)`. Grants per tech plan 9.3 | Two active alerts for one appointment cannot be inserted (test). A cleared alert allows a new one for the same appointment. Each CHECK has a failing test | APPT-01, MIG-base | M |
| BE-ALERT-02 | Model, repository and helpers | `models.Alert`. `repository`: `get_active_for_appointment`, `get_for_update_by_appointment`, `get(db, id)`, `list_page`, `insert`, `list_for_appointment` (all states, newest first). `service.minutes_overdue(expected_departure_at, at) -> int` = `max(0, floor((at - expected_departure_at) / 60 s))` (BRD 8: "minutes overdue" is counted from the **expected departure**, not from the trigger time) | Helper unit tests. Repository has no commits | BE-ALERT-01 | S |
| BE-ALERT-03 | Overdue scan and first raise | `service.scan_overdue(db, *, clock) -> ScanResult(raised, repeated, expired, errors)`. A sync function using the sync session. Steps in one transaction per candidate (batch of at most 100 per tick): (1) **expire step** (BE-ALERT-04). (2) Select candidates with the SQL in section 8 (corrected version of techStack 7.1), `FOR UPDATE OF a SKIP LOCKED`, using `:now = clock.now()` and `:grace` from `get_alert_settings_sync(db, fresh=True)`. (3) For a candidate with no active alert: `apply_status(appt, "pending_checkout", system=True)` (only if currently `checked_in`), insert alert (`state=open`, `first_raised_at=now`, `repeat_count=0`, `last_sent_at=now`, `next_due_at=now + repeat_min`), `notifications.service.enqueue_for_alert(db, alert.id, kind="raised")`, `audit.record_sync(action="alert.raised", actor=None, entity_type="alert", entity_id=alert.id, data={"appointment_id", "expected_departure_at", "minutes_overdue"})`, `publish_after_commit("alert.raised", {"alert_id", "appointment_id"})`. Each candidate is processed in its own savepoint so one bad row cannot stop the tick | Visit that is overdue by grace + 1 s gets exactly one alert on the next tick. Running the scan twice in a row, or two scans concurrently, raises one alert (no duplicate, no unique-violation error). A missed tick is caught up by the next tick (test with the clock jumped 5 min). No alert for `scheduled`, `cancelled`, `completed`, or for a visit with a departure | BE-ALERT-02, SET, NOTIF-06, APPT-14, AUDIT | L |
| BE-ALERT-04 | Repeat, max repeats and unresolved | In the scan: for an `open` or `acknowledged` alert with `next_due_at <= now` and `repeat_count < alert_max_repeats` and IST time of `now` < `office_close_time` and IST date of `now` == IST date of `first_raised_at`: `repeat_count += 1`, `last_sent_at = now`, `next_due_at = now + repeat_min`, `enqueue_for_alert(kind="repeat")`, audit `alert.repeated`, publish `alert.updated`. **Expire step** (run first every tick): an `open` or `acknowledged` alert becomes `unresolved` when `repeat_count >= alert_max_repeats AND next_due_at <= now`, **or** `ist_time(now) >= office_close_time`, **or** the IST date of `now` is later than the IST date of `first_raised_at`. `mark_unresolved(db, alert)`: `state='unresolved'`, `unresolved_at=now`, `next_due_at=NULL`, cancel pending deliveries, audit `alert.unresolved`, publish `alert.updated`. The appointment stays `pending_checkout`. Unresolved alerts are **not** scanned again | After `max_repeats` repeats the alert is `unresolved` and no more notifications are enqueued. At or after close time open alerts become `unresolved` on the next tick. An unresolved alert never creates a second alert for the same appointment (regression test for the techStack 7.1 SQL bug, section 8) | BE-ALERT-03 | M |
| BE-ALERT-05 | Clear and duration extension | `service.clear_for_appointment(db, appointment_id, *, reason, actor)`: lock the appointment first (callers already hold it), then the active alert. If none, return (no-op). Set `state='cleared'`, `cleared_at`, `clear_reason`. `notifications.service.cancel_pending_for_alert`. Audit `alert.cleared` with `data={"appointment_id", "clear_reason"}`. Publish `alert.cleared`. Also `get_active_for_appointment(db, appointment_id)`. `service.on_duration_extended(db, appt)` implements techStack 5.2 and 19.3: new trigger = `expected_departure_at + grace`. If `now < new trigger`: if status is `pending_checkout`, `apply_status(to="checked_in", system=True)`, and clear any active alert (including `unresolved`) with reason `extended`. If an active alert remains (still overdue): `next_due_at = last_sent_at + repeat_min` (formula re-derived from current settings), alert text and `minutes_overdue` follow the new expected departure automatically because they are derived. Reason `cancelled` is reserved: appointments cannot be cancelled after check-in, so it is never produced in this release | Check-out clears alert and cancels deliveries (one transaction). Extension into the future returns the appointment to `checked_in` and closes the alert with `extended`. Extension that is still overdue keeps the alert. A later overdue period after an extension raises a **new** alert with `repeat_count=0`. Clear on an appointment with no alert does nothing and writes no audit | BE-ALERT-03 | M |
| BE-ALERT-06 | Acknowledge and remarks | `service.acknowledge(db, alert_id, actor)`: lock appointment then alert. `open` becomes `acknowledged` with `acknowledged_by`, `acknowledged_at = now`, audit `alert.acknowledged`, publish `alert.updated`. Already `acknowledged` or `unresolved`-and-acknowledged: idempotent, return as is, no second audit row. `unresolved` not yet acknowledged: record `acknowledged_by/at` but **keep** `state='unresolved'`. `cleared`: `409 INVALID_STATE`. **Repeats continue** after acknowledge (BR-30, BR-31). `service.add_remarks(db, alert_id, remarks, actor)`: allowed in `open`, `acknowledged`, `unresolved`; `cleared` gives `409 INVALID_STATE`. Remarks are **appended** to `alerts.remarks` as a new line `[DD Mon HH:mm IST] <full name>: <text>`; total length capped at 4000 (`VALIDATION_ERROR` beyond). Audit `alert.remarks` with `data={"remarks_len": n}` (text not copied). Publish `alert.updated`. Routes `POST /alerts/{id}/acknowledge` and `POST /alerts/{id}/remarks` (`require_role("security")`) | Acknowledge logs user and time and the state is `acknowledged`. Repeats still happen afterwards (test). Two simultaneous acknowledges give one audit row. Remarks lines are in order with author and IST time | BE-ALERT-03 | M |
| BE-ALERT-07 | Read endpoints and schemas | `GET /alerts?state&date&cursor&limit` for roles `security` and `ta`: `state` comma-separated (default `open,acknowledged,unresolved`), `date` = IST date of `first_raised_at`, sort `first_raised_at DESC, id DESC`, cursor on those two. `GET /alerts/{id}`. `AlertOut` per API-CONTRACT 3.5 (embeds the appointment through `appointments.service.build_out(with_alert=False)`, `minutes_overdue` computed at read time, `deliveries` from NOTIF with `recipient_label` and never a phone number). `AlertSummaryOut` for `build_out` | TA can read but not acknowledge (`403`). Deliveries show failed sends with a short error. `minutes_overdue` is correct against a frozen clock | BE-ALERT-02, NOTIF-01 | M |
| BE-ALERT-08 | SSE endpoint | `GET /stream/alerts` (`require_role("security")`), `text/event-stream`. On connect send `retry: 3000`. Subscribe (redis.asyncio pub/sub) to channel `ivms:events`. Forward only the event names in API-CONTRACT section 4, as `event: <name>` plus `data: <json ids>`. Send `: ping` every 15 s. Response headers `Cache-Control: no-cache`, `X-Accel-Buffering: no`. Re-validate the session every 60 s and close the stream if it was revoked or the user became inactive. Close the Redis subscription in a `finally` block on disconnect (no leak). Cap concurrent streams per user at 10 (config). Events never contain PII (IDs only). No event replay | A raised alert reaches a connected test client within 1 s. Ping arrives every 15 s (clock-controlled test). Deactivating the user closes their stream within 60 s. 100 connect and disconnect cycles leave no Redis subscribers (checked with `PUBSUB NUMSUB`). Works behind the Nginx config (`proxy_buffering off`) | BE-ALERT-03, CORE events, AUTH | L |
| BE-ALERT-09 | Celery task and schedule | `tasks.scan_overdue_task` on queue `default`, registered in `app.worker` beat schedule every 30 s with `expires=25` so a backlog is not replayed. Opens `core.db.sync_session()`, calls `scan_overdue(db, clock=SystemClock())`, commits, updates metrics. Wrap in try/except that records `alert_scan_errors_total` and re-raises after logging. `acks_late=True`, no automatic retry (the next tick is the retry). Exactly one beat instance is assumed (WORKER spec) | Task runs end to end in the integration test harness. A forced exception increments the error metric and does not stop the next tick. Task arguments are empty (no IDs, no PII) | BE-ALERT-03, WORKER | S |
| BE-ALERT-10 | Metrics and Prometheus rules | Metrics (defined in `metrics.py`): gauge `alert_monitor_last_success_timestamp` (set at the end of every successful scan, including when nothing was found), histogram `alert_monitor_scan_duration_seconds`, counter `alert_scan_errors_total`, gauge `alerts_active{state}` (open, acknowledged, unresolved), histogram `alert_raise_lag_seconds` (`first_raised_at - (expected_departure_at + grace)`, buckets 1, 5, 15, 30, 60, 120, 300), counter `alerts_raised_total`, `alerts_repeated_total`, `alerts_unresolved_total`. The worker process must expose them (WORKER exporter port). `monitoring/alert-rules.yml` for DevOps: `AlertMonitorStale` (`time() - alert_monitor_last_success_timestamp > 90` for 0 m, critical), `AlertRaiseLagHigh` (p95 of `alert_raise_lag_seconds` over 15 m `> 60`), `AlertScanErrors` (`increase(alert_scan_errors_total[5m]) > 0`), `UnresolvedAlertsPresent` (`alerts_active{state="unresolved"} > 0` for 10 m, warning), `WorkerDown`, `BeatDown` (heartbeat from WORKER). NOTIF contributes the outbox and failure rules (techStack 7.7, 13) | Killing the worker in a test environment turns `AlertMonitorStale` firing within 2 minutes (manual drill documented). `promtool check rules` passes in CI. The metric is emitted even when there are no candidates | BE-ALERT-09, CORE metrics | M |
| BE-ALERT-11 | Time-travel and race tests | Section 10 | All cases pass. `service.py` coverage 85% or higher | all above, TEST fixtures | L |

## 7. Interfaces

HTTP: API-CONTRACT 3.5 and section 4 (`/alerts`, `/alerts/{id}`, `/acknowledge`, `/remarks`, `/stream/alerts`).

Python (as in MODULE-INTERFACES; sync functions are for Celery, async for the API):

```python
def  scan_overdue(db, *, clock) -> ScanResult                         # sync, Celery
def  mark_unresolved(db, alert) -> None                                # sync, used by the scan
async def clear_for_appointment(db, appointment_id, *, reason, actor) -> None
async def on_duration_extended(db, appt) -> None
async def acknowledge(db, alert_id, actor) -> Alert
async def add_remarks(db, alert_id, remarks, actor) -> Alert
async def list_alerts(db, *, states, date, cursor, limit) -> Page[Alert]
async def get_alert(db, id) -> Alert
async def get_active_for_appointment(db, appointment_id) -> Alert | None
async def list_for_appointment(db, appointment_id) -> list[Alert]
def  minutes_overdue(expected_departure_at, at) -> int
```

`clear_for_appointment` and `on_duration_extended` are called from async API services. Both have a `_sync` twin only if a Celery caller needs one (none in this release).

Events published: `alert.raised`, `alert.updated`, `alert.cleared` (IDs only).

## 8. Rules, validation and edge cases

**Candidate SQL** (corrected from techStack 7.1; the original left-joins only `open` and `acknowledged` alerts, so an appointment with an `unresolved` alert looked as if it had none and a second alert would have been inserted, violating the partial unique index):

```sql
SELECT a.id
FROM appointments a
JOIN visits v ON v.appointment_id = a.id
LEFT JOIN alerts al ON al.appointment_id = a.id AND al.state <> 'cleared'
WHERE a.status IN ('checked_in', 'pending_checkout')
  AND v.actual_departure_at IS NULL
  AND :now >= a.expected_departure_at + make_interval(mins => :grace)
  AND (
        al.id IS NULL                                            -- first raise
        OR (al.state IN ('open','acknowledged') AND :now >= al.next_due_at)   -- repeat
      )                                                          -- 'unresolved' is never picked
ORDER BY a.expected_departure_at
LIMIT 100
FOR UPDATE OF a SKIP LOCKED;
```

- `FOR UPDATE` is applied to `a` only: Postgres does not allow locking the nullable side of an outer join. After the appointment is locked, the alert row is loaded and locked separately (`SELECT ... FOR UPDATE`). **Lock order everywhere: appointment, visit, alert.**
- `:now` is `clock.now()` (production: `SystemClock`, same VM and kernel clock as Postgres). Tests inject `FrozenClock`.
- The monitor uses **fresh** settings every tick (no cache), so a TA change applies at the next tick.

**State machine of the alert**

```
open ──ack──► acknowledged
open / acknowledged ──repeat (due)──► same state, repeat_count+1
open / acknowledged ──max repeats | office close | next IST day──► unresolved
open / acknowledged / unresolved ──check-out | extended into future──► cleared
```

- `repeat_count` counts **repeats after the first send** (first raise = 0). With `alert_max_repeats = 8` the alert sends the raise plus up to 8 repeats, then becomes `unresolved`.
- The first alert always fires, even after office close (a visitor still inside after closing is exactly the case Security must hear about). It becomes `unresolved` on the next tick because of the close-time rule, so no repeats follow overnight (techStack 7.6).
- `unresolved` alerts stay visible with the red "Unresolved" badge until the departure is recorded (check-out clears them). Acknowledging or adding remarks to an unresolved alert records the user and text but does not change its state (see section 12).
- A `pending_checkout` visit whose alert is `unresolved` can still be checked out any day.

**Latency.** Target: alert raised within 60 s of the trigger. Beat every 30 s gives a worst case of about 30 s plus processing. `alert_raise_lag_seconds` measures it. End-to-end delivery latency is measured by NOTIF.

**Idempotency.** Two overlapping scans: `SKIP LOCKED` makes the second skip locked appointments. If both run sequentially the second sees `al.next_due_at` in the future and does nothing.

**Overdue minutes** are counted from `expected_departure_at` (BRD 8 message content: "minutes overdue").

**Error codes:** `NOT_FOUND`, `INVALID_STATE` (acknowledge or remarks on a cleared alert), `VALIDATION_ERROR`, `FORBIDDEN`.

## 9. Security, privacy and audit

- Roles: Security for acknowledge, remarks and the SSE stream. TA and Security for the two read endpoints (TA read-only, API-CONTRACT 5).
- SSE events carry **IDs only**. The client refetches through the normal API, so PII never rides Redis pub/sub. No PII in Celery arguments, logs or metric labels (labels are states only, never names or IDs).
- Audit actions: `alert.raised`, `alert.repeated`, `alert.acknowledged`, `alert.remarks`, `alert.cleared`, `alert.unresolved`. System actions have `actor = None`. `data` holds IDs, times, counts and `remarks_len`. Remark **text** lives only in `alerts.remarks` (purged with the appointment).
- `recipient_label` (for example "Desk 1") is shown for deliveries, never a phone number.
- The SSE endpoint re-validates the session so a deactivated user stops receiving events.

## 10. Testing requirements

All time-based tests use `FrozenClock` and advance it explicitly.

Unit
- `minutes_overdue` boundaries (0, 59 s, 60 s, negative).
- Expiry predicate (max repeats, close time, next day), including exactly equal to close time and 20:59 versus 21:00.
- Remarks line formatting and the 4000 cap.

Integration (real Postgres and Redis)
- Time travel: expected departure 11:00, grace 15. At 11:14:59 no alert. At 11:15:00 one alert, status `pending_checkout`, one `alert.raised` audit row, one outbox set, one event. At 11:30 repeat 1. Up to repeat 8, then `unresolved` at the next due time.
- Close time: visit overdue at 20:55 with close 21:00. Raise at 20:55 (grace passed), repeat at 21:10 turns into `unresolved`, not a repeat.
- Raise after close time: alert raised once, `unresolved` on the next tick, no repeat.
- Next-day: an alert still `open` at 08:00 the next day becomes `unresolved`.
- Unresolved alert is not re-raised (regression for the SQL bug) and does not cause a unique violation.
- Extension: into the future clears with `extended` and returns `checked_in`. Still overdue keeps the alert. New overdue later raises a new alert with `repeat_count=0`.
- Check-out clears, cancels `pending` deliveries (assert statuses), publishes `alert.cleared`. Check-out of an `unresolved` alert clears it.
- Acknowledge: user and time stored, repeats continue, idempotent, `cleared` gives `INVALID_STATE`, unresolved stays unresolved.
- Remarks: appended order, author, IST timestamp, cleared gives `INVALID_STATE`.
- No alert for `scheduled`, `cancelled`, `completed`, or a no-show appointment past its time.
- Settings: grace changed from 15 to 5 between ticks is used on the next tick.
- Concurrency: two concurrent `scan_overdue` runs on the same data raise exactly one alert. Acknowledge and check-out at the same time end in `cleared` with no deadlock (lock order test).
- Missed ticks: jump the clock 10 minutes with no scan, then scan once: one alert, correct `minutes_overdue`.
- Failure isolation: one candidate that raises (monkeypatched) does not stop the others, error metric increments.
- SSE: client receives `alert.raised`, `alert.updated`, `alert.cleared`, `visit.updated`, `appointment.created`. Pings arrive. Revoked session closes the stream. No subscriber leak. TA and anonymous get `403` and `401`.
- RBAC matrix for all alert routes.
- Metrics: `alert_monitor_last_success_timestamp` advances on an empty scan and does not advance when the scan raises.
- PII grep over audit, logs, Redis messages, Celery task args.

Manual drill (documented in the runbook): stop the worker container and confirm `AlertMonitorStale` fires and IT is paged.

## 11. Definition of Done

- [ ] All tasks merged with acceptance criteria ticked.
- [ ] Global DoD from [BE/SPEC.md](../../SPEC.md) section 7.
- [ ] Scan is idempotent under concurrency (test green in CI 20 runs in a row).
- [ ] `promtool check rules` passes and the rules file is delivered to DevOps.
- [ ] Alert latency under 60 s verified on staging with real MSG91 test numbers (phase 4 exit).
- [ ] Dead-man's switch drill performed once on staging.

## 12. Open items and assumptions

- **SQL correction.** The candidate query in techStack 7.1 must exclude appointments that have an `unresolved` alert (see section 8). Proposed to be fixed in the tech plan.
- **How an `unresolved` alert is "dismissed".** techStack 7.6 says it stays visible "until a departure is recorded or Security records a remark and acknowledges". The contract has no state for "unresolved and acknowledged". Implemented: state stays `unresolved`, `acknowledged_by/at` and remarks are recorded, and it leaves the active list only when cleared. Confirm with Security and add a contract rule or state if they want it to drop off the list after acknowledgement.
- **`alert_max_repeats` = 8 and `office_close_time` = 21:00** are placeholders (BRD open item #11, techStack 19.3). Meaning of `repeat_count` (repeats after the first send) is an assumption.
- **Next-day rule** (an alert from a previous IST date becomes `unresolved`) is an assumption to avoid repeats overnight when close time is misconfigured.
- **Remarks after check-out.** `add_remarks` on a cleared alert is rejected. Check-out `remarks` are captured at check-out time (VISIT). Confirm whether Security needs to add remarks after the alert is cleared.
- **Contract gaps:** (1) `GET /alerts` `date` is not defined; this spec uses the IST date of `first_raised_at`. (2) API-CONTRACT 3.5 text says recipients appear as `recipient_label`, but the `deliveries[]` object has no `recipient_label` field. This spec adds it. (3) `AlertSummary` has no `state` for cleared or `clear_reason`, which the detail screen's alert history may want.
- **Shared migration.** `alerts` (this module) and `notification_deliveries` (NOTIF) share migration number `0007` in MODULE-INTERFACES but have different owners. Proposal: this module creates `0007_alerts_notifications` with `alerts`, NOTIF adds its table to the same revision in a follow-up merge request before first release, or ships a chained revision. MIG owner decides.
- **Proposed additions to MODULE-INTERFACES:** `alerts.service.get_active_for_appointment`, `list_for_appointment`, `minutes_overdue`. Sync versus async split noted in section 7. `core.events.publish_after_commit` must work with both the async and the sync session.
- **Metrics from Celery.** Metrics are produced in the worker process, so WORKER must expose an HTTP metrics endpoint on the worker (not only on the API).
- Escalation beyond repeats (calling a lead, paging) is not in the BRD.
