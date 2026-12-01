# Background worker (BE/app/worker/)

| Item | Detail |
|---|---|
| Module ID | WORKER |
| Path | BE/app/worker/ |
| Layer | Backend |
| Roadmap phase | 0 Foundations (scaffold), grows in phases 1 to 5 as tasks are registered |
| Suggested skills | Celery 5 (beat, queues, retries, signals), Redis, Prometheus multiprocess mode |
| Status | Not started |

## 1. Purpose

WORKER owns the Celery application and the rules every background task follows: queue routing, the beat schedule, a database-session wrapper for tasks, the "IDs only" argument rule, the heartbeat that proves the monitor machinery is alive, and the guard that keeps beat to exactly one instance. Business tasks (alert scan, notifications, purge, audit verification) live in their own modules and are registered here by name. WORKER makes the alert pipeline observable and safe to run, which supports the BRD target that alerts fire within 1 minute and never fail silently.

## 2. Traceability

- BRD: BR-12, BR-13, BR-30 (monitoring and alert repetition run on a schedule), Section 9 (alerts within 1 minute, failed sends visible), BR-36 (nightly purge).
- Tech plan: 3 (Celery, Redis), 4.2 (worker and beat containers, exactly one beat), 4.4 (alert flow), 5.4 (tasks carry IDs only), 7.1 (30 s tick), 7.7 (dead-man's switch), 12.2 (compose commands), 13 (queue depth, worker up), 19.4 (beat misconfigured as two instances).
- Interfaces: BE/MODULE-INTERFACES.md Section 4 (Celery task registry).

## 3. Dependencies

- Needs: CORE (config, `sync_session`, hooks, events, metrics, logging), Redis.
- Used by: ALERT, NOTIF, AUDIT, RET, AUTH (task bodies), DevOps (container commands, health checks), TEST (eager mode and fixtures).

## 4. Folder contents

```
worker/
  __init__.py          # exposes celery_app so that `celery -A app.worker` works
  celery_app.py        # Celery() instance and configuration
  beat_schedule.py     # the schedule, built from the task registry
  db_task.py           # @db_task decorator: sync session, commit, post-commit hooks, metrics, retries
  dispatch.py          # enqueue_after_commit(), ids-only validator
  heartbeat.py         # core.heartbeat_task, queue depth gauges
  metrics_exporter.py  # multiprocess metrics HTTP endpoint for worker processes
  beat_guard.py        # single-instance lock for beat
  registry.py          # the canonical list of task names, queues and schedules
```

## 5. Scope

In scope: Celery app, queue topology, schedule definitions, task base behaviour, dispatch helper, heartbeat, worker metrics exposure, beat singleton guard, container commands.

Out of scope: the task bodies. `alerts.scan_overdue_task` (ALERT), `notifications.*` (NOTIF), `audit.verify_chain_task` (AUDIT), `retention.purge_task` (RET), `auth.cleanup_task` (AUTH) are written by those modules. Compose and Prometheus rules (DevOps).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-WORKER-01 | Celery app and configuration | `celery_app.py`: `Celery("ivms", broker=REDIS_URL, backend=None)` (no result backend, tasks report through the DB and metrics). Config: JSON serializer only (`accept_content=["json"]`), `timezone="Asia/Kolkata"` (crontab entries are in IST), `enable_utc=True`, `task_acks_late=True`, `task_reject_on_worker_lost=True`, `worker_prefetch_multiplier=1`, `task_time_limit=120`, `task_soft_time_limit=90`, `broker_connection_retry_on_startup=True`, `broker_transport_options={"visibility_timeout": 3600}`, queues `default` and `notifications` with `task_default_queue="default"`, routing by task name prefix (`notifications.*` to `notifications`). `autodiscover` imports `app.alerts.tasks`, `app.notifications.tasks`, `app.audit.tasks`, `app.retention.tasks`, `app.auth.tasks` (missing modules are skipped with a log line until they exist). `CELERY_ALWAYS_EAGER` only when `env=test` | `celery -A app.worker inspect registered` lists every task name in the registry that exists so far. Pickle payloads are rejected. A task exceeding the soft limit raises `SoftTimeLimitExceeded` | BE-CORE-01 | M |
| BE-WORKER-02 | `@db_task` decorator | `db_task.py`: wraps a function `fn(db, *ids)` as a Celery task with an explicit `name=`. Opens `core.db.sync_session()`, runs `fn`, commits, runs post-commit callbacks. Records `celery_task_duration_seconds{task}` and `celery_task_failures_total{task}`. Logs start, end and failure with the task name and request-style correlation id (`task_id`). Retry policy per task: `autoretry_for` transient errors (`OperationalError`, `redis.ConnectionError`, `httpx.TransportError`), exponential backoff with jitter (`retry_backoff=True`, `retry_jitter=True`, `max_retries` default 3). Exceptions never include arguments in the log beyond IDs. Binds `task_id` into the logging context | Unit test with eager mode: success commits, exception rolls back, transient error retries and then succeeds. Failure metric increments. Log line contains task name and id and nothing else from the arguments | BE-WORKER-01, BE-CORE-02, BE-CORE-10, BE-CORE-11 | M |
| BE-WORKER-03 | `enqueue_after_commit` and IDs-only rule | `dispatch.py`: `enqueue_after_commit(db, task_name: str, *ids: UUID \| str, queue: str \| None = None, countdown: int = 0)` registers a post-commit callback (CORE `register_post_commit`) that calls `celery_app.send_task`. Validator `assert_ids_only(args)`: every argument must be a `UUID`, a UUID-formatted string or an `int` primary key; anything else raises `TypeError`. A Celery `before_task_publish` signal applies the same validator to **every** published task as a second line of defence. Rolled-back transactions dispatch nothing (the callback never runs) | A task call with a string `"9876543210"` or an email raises. A rolled-back transaction leaves the queue empty. Redis unavailable at dispatch time is logged and counted, it does not fail the request (the beat-driven outbox scan repairs it, see NOTIF) | BE-WORKER-01, BE-CORE-02 | S |
| BE-WORKER-04 | Task registry and beat schedule | `registry.py` holds one table that matches BE/MODULE-INTERFACES.md Section 4: name, queue, schedule. `beat_schedule.py` builds `celery_app.conf.beat_schedule` from it: `alerts.scan_overdue_task` every 30 s (default queue); `notifications.poll_delivery_status` every 15 s (notifications queue); `audit.verify_chain_task` crontab 03:00 IST; `retention.purge_task` crontab 02:00 IST; `core.heartbeat_task` every 30 s. A startup check refuses to start beat if two entries share a name. The schedule uses `expires` (for example 25 s for the scan task) so a backlog after downtime does not replay stale ticks | A unit test parses the task registry table from MODULE-INTERFACES.md and asserts the registry matches it (names, queues, intervals). Schedule contains no duplicate names. After a 10 minute beat outage, only one scan tick runs on recovery, not twenty | BE-WORKER-01 | S |
| BE-WORKER-05 | Heartbeat and queue depth | `heartbeat.py`: task `core.heartbeat_task` sets `worker_heartbeat_timestamp` and `celery_queue_length{queue}` (Redis `LLEN` on `default` and `notifications`). It is the proof that beat is scheduling **and** a worker is consuming. The alert module sets `alert_monitor_last_success_timestamp` itself after each successful scan. Also write the last heartbeat time to Redis key `ivms:worker:heartbeat` (TTL 120 s) so `/readyz` extensions or ops scripts can read it | Metric updates every 30 s in staging. Stopping the worker makes the timestamp stale and the Prometheus rule "stale over 90 s" (DevOps) fires in a drill | BE-WORKER-02, BE-CORE-11 | S |
| BE-WORKER-06 | Worker metrics exposure | `metrics_exporter.py`: with prefork workers the default registry is per process. Use Prometheus multiprocess mode (`PROMETHEUS_MULTIPROC_DIR=/tmp/prom-worker`), and start an HTTP server on port 9102 in the worker main process from the `worker_ready` signal that serves the aggregated multiprocess registry. Clean the directory on worker start. Gauges that are timestamps use `multiprocess_mode="livemostrecent"` | Scraping `worker:9102/metrics` shows `alert_monitor_last_success_timestamp` and `worker_heartbeat_timestamp` with concurrency 4. Port is internal network only | BE-WORKER-05 | M |
| BE-WORKER-07 | Exactly-one-beat guard | `beat_guard.py`: before beat starts, acquire Redis lock `ivms:beat:lock` with `SET NX PX 60000` and a background renew every 20 s (custom beat entry point `python -m app.worker.beat_guard` that then starts the scheduler). If the lock is held by another instance, exit non-zero with a clear message and let Docker restart policy retry. Note in the runbook: Compose must have a single `beat` service with `replicas` 1. The alert scan is idempotent and row-locked, so a duplicate beat can never double-alert, but the guard prevents wasted work and confusing logs | Starting two beats: the second exits with the message. Killing the first lets the second acquire after 60 s at most. Scan still produces one alert per overdue appointment in a test that runs two schedulers on purpose | BE-WORKER-04 | S |
| BE-WORKER-08 | Container commands and health checks | Document and test the commands used by Compose: worker `celery -A app.worker worker -Q default,notifications -c 4 --loglevel INFO`, beat `python -m app.worker.beat_guard`. Worker health check: `celery -A app.worker inspect ping -d celery@$HOSTNAME`. Beat health check: lock key present and renewed within 60 s. Graceful shutdown: `SIGTERM` finishes the current task (stop grace period 60 s) | `docker compose up` shows worker and beat healthy. `docker stop worker` mid-task does not lose the task (acks late and redelivery) | BE-WORKER-06, BE-WORKER-07, BE-APP-09 | S |
| BE-WORKER-09 | Worker integration tests | Using testcontainers (Redis, Postgres): the full chain `beat tick -> task -> DB write -> post-commit event`, redelivery after a killed worker (acks late), and the IDs-only signal guard. Provide a `run_beat_tick(name)` test helper that executes one scheduled task synchronously with a `FrozenClock` where applicable | Tests run in CI under 2 minutes. Helper is used by ALERT and RET tests | BE-WORKER-03, BE-WORKER-04 | M |

## 7. Interfaces

| Item | Detail |
|---|---|
| `app.worker.celery_app` | The Celery instance (`celery -A app.worker`) |
| `@db_task(name="alerts.scan_overdue_task", queue="default")` | Decorator other modules use to define tasks with a DB session and metrics |
| `dispatch.enqueue_after_commit(db, task_name, *ids, queue=None, countdown=0)` | The only way services enqueue work. NOTIF uses it for `send_notification`, AUTH and USERS (through `notifications.email.send_email`) for emails |
| `registry.TASKS` | Names, queues and schedules, mirrors BE/MODULE-INTERFACES.md Section 4 |
| Metrics | `worker_heartbeat_timestamp`, `celery_queue_length{queue}`, `celery_task_duration_seconds{task}`, `celery_task_failures_total{task}` |
| Queues | `default` (scan, audit, purge, heartbeat), `notifications` (sends, polling, emails) |
| Redis keys | `ivms:beat:lock`, `ivms:worker:heartbeat` (no PII) |

## 8. Rules, validation and edge cases

- **IDs only**: task arguments are UUIDs or integer IDs. The task loads data from the database at run time. Redis is not encrypted at rest and must never hold PII.
- **Idempotency**: every task must be safe to run twice. Retries and redelivery after a worker crash are normal. The task author states the idempotency mechanism in the module spec (the alert scan uses row locks and the unique non-cleared alert index).
- **One beat**: exactly one instance. If it is down, alerts stop, which is why the heartbeat metric and the monitor metric are alerted on separately by DevOps (tech plan 7.7).
- **Time**: crontab entries are IST. The scan uses the database clock, never the worker's clock.
- **Backlog**: the schedule sets `expires` so a stalled queue does not replay hundreds of stale ticks. A stale scan tick is dropped because the next tick does the same work.
- **Time limits**: soft 90 s, hard 120 s. Tasks that may exceed that (purge) override with a documented value.
- **Failure visibility**: a task that exhausts retries logs an error with its name and ID and increments the failure metric. Notification failures are additionally stored in `notification_deliveries` so Security can see them.
- **Redis outage**: the API keeps working (dispatch failure is logged). The outbox scan in NOTIF re-dispatches `pending` rows after Redis returns.

## 9. Security, privacy and audit

- JSON serializer only, so a poisoned message cannot run code (no pickle).
- No PII in task arguments, Redis keys, task logs, or metrics labels (enforced by the validator and the label allow-list).
- Redis is password protected on an internal network (DevOps). The broker URL comes from a secret.
- WORKER writes no audit rows itself. Tasks that change business state write audit rows with the system actor (`actor=None`) through `audit.service.record_sync`.
- The worker container needs outbound network access only for MSG91 and SMTP (tech plan 12.6). It has no inbound ports besides the internal metrics port.

## 10. Testing requirements

- Unit: IDs-only validator (UUID, int, bad string, nested list), registry versus interfaces table, schedule uniqueness, retry configuration.
- Integration (testcontainers): `@db_task` commit and rollback, post-commit dispatch, redelivery after worker kill, beat guard with two instances, heartbeat metric updates, queue length gauge.
- Failure drills documented as a test or a runbook item: Redis down for 2 minutes then up, worker killed during a scan, beat stopped for 10 minutes.
- Security: attempt to publish a pickle message and a task with PII arguments, both rejected.

## 11. Definition of Done

- [ ] All items in the Global Definition of Done in BE/SPEC.md Section 7.
- [ ] Every task in the registry is routed to the right queue and scheduled as listed.
- [ ] IDs-only rule enforced in code (dispatch helper and publish signal), not only by convention.
- [ ] Heartbeat and worker metrics visible through the metrics endpoint with concurrency greater than 1.
- [ ] Exactly-one-beat guard proven by test and described in the runbook.
- [ ] Container commands and health checks documented and tested.

## 12. Open items and assumptions

- **Interface gap:** `dispatch.enqueue_after_commit` is not named in BE/MODULE-INTERFACES.md although NOTIF says it "registers the Celery task to be dispatched after commit". Add it to the interfaces file. Also `auth.cleanup_task` (expired sessions and tokens, daily 04:00 IST, see AUTH-12) is not in the task registry table. Add it.
- Assumption: worker concurrency 4 and the two-queue split come from tech plan 12.2. Revisit after load test.
- Assumption: `task_time_limit` 120 s is enough for the scan with tens of overdue rows. The purge task overrides it.
- Assumption: worker metrics port 9102 and the multiprocess approach. If DevOps prefers a Celery exporter container, BE-WORKER-06 shrinks but the metric names stay.
- Open (tech plan 19.7): availability target. A second worker or a standby VM is out of scope until the target is raised.
