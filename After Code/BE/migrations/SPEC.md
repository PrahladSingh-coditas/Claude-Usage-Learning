# Database migrations (BE/migrations/)

| Item | Detail |
|---|---|
| Module ID | MIG |
| Path | BE/migrations/ (plus `BE/alembic.ini`) |
| Layer | Backend |
| Roadmap phase | 0 (setup and migration 0001), then one migration per phase 1 to 5 |
| Suggested skills | Alembic, PostgreSQL (roles, grants, triggers, extensions), SQLAlchemy 2.0 |
| Status | Not started |

## 1. Purpose

MIG owns how the database schema is created and changed: the Alembic setup, naming conventions, the PostgreSQL extensions and roles with their grants, the migration review gate, the expand-then-contract policy, and the safety net before production migrations. Other modules **write** the migration for their own tables (see the ownership table in BE/MODULE-INTERFACES.md). MIG sets the rules, supplies helpers, creates migration 0001 and reviews the others.

## 2. Traceability

- BRD: BR-35 (immutable audit), BR-36 (purge), Section 9 (encryption at rest, audit immutability).
- Tech plan: 6.1 (tables), 6.2 (pgcrypto), 9.3 (DB roles and immutability), 10 (purge role), 12.5 (release, rollback, dump before migration), 19.4.
- Interfaces: BE/MODULE-INTERFACES.md Section 1 (table ownership and migration numbers).

## 3. Dependencies

- Needs: CORE (`Base` with the naming convention, config for the migrator URL), a PostgreSQL 16 instance.
- Used by: every module that owns a table, RET (purge grants), TEST (schema bootstrap), DevOps (`migrate` Compose service and the pre-migration backup).

## 4. Folder contents

```
BE/alembic.ini
BE/migrations/
  SPEC.md
  env.py                       # async-capable Alembic env, uses the migrator DSN
  script.py.mako               # revision template (header comment: owner module, expand or contract)
  helpers.py                   # grant helpers, updated_at trigger helper, enum helper
  pre_migrate.sh               # backup hook used by the deploy migrate job
  lint_migrations.py           # expand/contract linter used in CI
  versions/
    0001_extensions_roles.py           # MIG
    0002_users_auth.py                 # USERS and AUTH
    0003_audit_log.py                  # AUDIT
    0004_app_settings.py               # SET
    0005_appointments.py               # APPT
    0006_visits.py                     # VISIT
    0007_alerts_notifications.py       # ALERT and NOTIF
    0008_purge_grants.py               # RET
```

## 5. Scope

In scope: Alembic configuration, conventions, helpers, linter, migration 0001, the role and grant model, the pre-migration backup hook, the test harness that proves migrations apply cleanly and match the models, and review of migrations 0002 to 0008.

Out of scope: the table definitions and constraints inside 0002 to 0008 (the owner modules write them, using this spec's rules), the Postgres server configuration and the backup storage (DevOps), data migration scripts for production data (none planned for release 1).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-MIG-01 | Alembic setup | `alembic.ini` (script location `migrations`, no DB URL in the file). `env.py`: reads `DATABASE_URL_MIGRATOR` from CORE config, runs with an async engine through `connection.run_sync` (or a sync engine, the team picks one, both are allowed because migrations are run by a one-shot job), `compare_type=True`, `compare_server_default=True`, `target_metadata = core.base.Base.metadata` with the shared naming convention, `version_table_schema="public"`, a single transaction per migration (`transaction_per_migration=True`), `lock_timeout` 5 s and `statement_timeout` 5 min set at the start of each migration so a blocked DDL fails fast instead of freezing the app. File template adds a header: `Owner module`, `Phase`, `Kind: expand \| contract`. Revision ids are sequential numeric (`0001`, `0002`) and the file name includes a short slug | `alembic upgrade head` on an empty database succeeds. `alembic revision -m x` produces the template. A migration that waits more than 5 s for a lock fails with a clear error | BE-CORE-01, BE-CORE-13 | M |
| BE-MIG-02 | Migration 0001: extensions and roles | Creates extensions `pgcrypto` and `citext` (`CREATE EXTENSION IF NOT EXISTS`). Creates roles (idempotent `DO $$ ... IF NOT EXISTS` blocks) `app_rw`, `purge_role`, `readonly_ops` as `LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE`, with no password in the migration. `migrator` is created by the DB bootstrap (it owns the schema and runs the migration), not by the migration itself. `REVOKE ALL ON SCHEMA public FROM PUBLIC`, `GRANT USAGE ON SCHEMA public TO app_rw, purge_role, readonly_ops`. `REVOKE CREATE ON SCHEMA public FROM app_rw, purge_role, readonly_ops`. `ALTER ROLE app_rw SET statement_timeout = '15s'` and `purge_role` `'10min'`. Creates the shared trigger function `set_updated_at()` (sets `NEW.updated_at = now()`). **No default privileges**: each migration grants explicitly per table (least privilege, see Section 8) | Roles exist after `alembic upgrade head` and cannot create objects. `\dx` shows both extensions. Re-running the role block twice is harmless. A test connects as `app_rw` and fails `CREATE TABLE` | BE-MIG-01 | M |
| BE-MIG-03 | Migration helpers | `helpers.py`: `grant(table, privileges, to_role)` (emits `GRANT ... ON TABLE ... TO ...`), `grant_sequences(table_or_seq, to_role)`, `create_updated_at_trigger(table)`, `create_enum(name, values)` and `drop_enum`, `add_check(table, name, expr)`, `uuid_pk()` column factory (`gen_random_uuid()` default), `timestamptz(name, nullable, default_now)`. Owners use these so grants and naming look the same in every migration | Unit tests render the SQL for each helper. A migration written with the helpers produces constraint names that follow the convention (`pk_`, `fk_`, `uq_`, `ck_`, `ix_` prefixes) | BE-MIG-01 | S |
| BE-MIG-04 | Role provisioning and passwords | Roles are created without passwords (BE-MIG-02). Provide `migrations/sql/set_role_passwords.sql.template` and the contract for the deploy script: it reads Docker secrets (`db_pw_app_rw`, `db_pw_purge`, `db_pw_readonly`, `db_pw_migrator`) and runs `ALTER ROLE ... PASSWORD ...` over a local socket with `\set` variables (never in a command line argument, never in logs). Document `pg_hba.conf` expectations: `scram-sha-256`, internal network only. Also provide a dev-only `make db-bootstrap` that creates the `migrator` role and the database | Fresh dev database: `make db-bootstrap migrate` works. No password appears in process lists or in the Alembic log. Documented procedure for rotating a role password without downtime | BE-MIG-02 | S |
| BE-MIG-05 | Expand/contract linter | `lint_migrations.py`, run in CI on every changed file in `versions/`. Fails on: `DROP TABLE`, `DROP COLUMN`, `ALTER COLUMN ... TYPE`, `RENAME`, adding `NOT NULL` without a default or a backfill in the same file, creating an index without `CONCURRENTLY` on a table that already has rows in production (list kept in the linter), unless the file header says `Kind: contract` and the merge request has the label `contract-migration`. Also fails on any `GRANT` to `PUBLIC`, any `GRANT ... ON audit_log` other than `SELECT` for `app_rw` and `readonly_ops`, and any `UPDATE` or `DELETE` privilege on `audit_log` | Seeded bad migrations (one per rule) each fail with a readable message. The eight planned migrations pass | BE-MIG-01 | M |
| BE-MIG-06 | Pre-migration backup hook | `pre_migrate.sh`, called by the deploy job and the `migrate` Compose service entry before `alembic upgrade head` in staging and production: runs `pg_dump -Fc` with the migrator role to `/backups/pre-migrate-<revision>-<timestamp>.dump`, verifies the file with `pg_restore --list`, and aborts the deploy (non-zero exit) if the dump fails. Skipped when `ENV` is `dev` or `test`. Also checks `alembic current` and refuses to run if the database is at a revision unknown to the code (someone ran a newer code version) | Staging deploy takes a dump before the migration. A failing dump stops the migration. The script never prints connection strings. Dumps are named with the target revision for easy rollback | BE-MIG-01 | S |
| BE-MIG-07 | Migration test harness | pytest module `tests/migrations/`: (1) `upgrade head` on an empty testcontainers Postgres, (2) `alembic check` shows no pending autogenerate differences between models and migrations, (3) grants test (see Section 8 matrix) connects as each role and asserts allowed and denied statements, (4) `downgrade base` works in dev and test only (for developers, production relies on expand/contract and backups), (5) idempotency: second `upgrade head` is a no-op, (6) a populated-database test applies each new migration on top of seed data from the previous revision | CI fails when a model changes without a migration. The grants matrix test passes for all eight migrations. Harness runs in under 90 s | BE-MIG-02, BE-MIG-03 | M |
| BE-MIG-08 | Migration review gate | Process task and checklist file `migrations/REVIEW_CHECKLIST.md`: owner module author writes the migration, MIG reviewer checks: naming convention, explicit grants per role, `NOT NULL` and `CHECK` constraints that mirror the tech plan (for example `expected_departure_at` check, `cancel_reason` required when cancelled, `actual_departure_at >= actual_arrival_at`), FK `ON DELETE CASCADE` where purge relies on it, indexes from tech plan 6.1, partial unique index on alerts, expand-only unless labelled. Reviews migrations 0002 to 0008 as they arrive | Each of the seven owner migrations has a MIG review recorded in its merge request. Checklist is linked from the merge request template | BE-MIG-05 | S |
| BE-MIG-09 | Dev workflow commands | Makefile targets `migrate`, `migrate-new name=...`, `db-reset` (dev only: drop, create, migrate, seed), `migrate-check` (the linter plus `alembic check`). Document how to resolve two developers creating the same revision number (rebase and renumber before merge, never edit a merged migration) | Documented in `BE/README.md`. `make db-reset` takes under 30 s | BE-MIG-01, BE-MIG-05 | S |

## 7. Interfaces

| Item | Detail |
|---|---|
| Revision list | The eight files in Section 4, ids `0001` to `0008`, ownership as in BE/MODULE-INTERFACES.md Section 1 |
| `helpers.py` | `grant`, `grant_sequences`, `create_updated_at_trigger`, `create_enum`, `add_check`, `uuid_pk`, `timestamptz` |
| Roles | `migrator` (DDL, owns objects), `app_rw`, `purge_role`, `readonly_ops` |
| Config | `DATABASE_URL_MIGRATOR` (used only by the `migrate` job), `ENV` |
| DB functions created in migrations | `set_updated_at()` (0001), `audit_compute_hash(...)` and `audit_insert(...)` (0003, AUDIT) |
| Make targets | `migrate`, `migrate-new`, `db-reset`, `migrate-check` |

## 8. Rules, validation and edge cases

**Roles and grants.** `app_rw` is the application login. `migrator` is the only role that can run DDL. Grants are explicit per table in the migration that creates it (no `ALTER DEFAULT PRIVILEGES`), so a new table is never accidentally writable.

| Table group | `app_rw` | `purge_role` | `readonly_ops` |
|---|---|---|---|
| `users` | SELECT, INSERT, UPDATE | none | none |
| `sessions`, `email_verification_tokens`, `password_reset_tokens` | SELECT, INSERT, UPDATE, DELETE (cleanup job) | none | none |
| `audit_log` | **SELECT only** (writes go through `audit_insert()`) | none (writes through `audit_insert()` only) | SELECT |
| `app_settings` | SELECT, INSERT, UPDATE | none | SELECT |
| `appointments`, `appointment_schedule_history` | SELECT, INSERT, UPDATE (no DELETE) | SELECT, DELETE | none |
| `visits`, `time_corrections` | SELECT, INSERT, UPDATE (no DELETE) | SELECT, DELETE | none |
| `alerts`, `notification_deliveries` | SELECT, INSERT, UPDATE (no DELETE) | SELECT, DELETE | none |
| Sequences | USAGE, SELECT where a table has a serial or identity column | none | none |
| Functions | EXECUTE on `audit_insert` | EXECUTE on `audit_insert` | none |

- `readonly_ops` has `pg_monitor` membership for the exporters and sees no interviewee tables (they hold PII). This is stricter than the tech plan 9.3 line "SELECT for monitoring/exporters". See Section 12.
- `app_rw` never gets DELETE on interviewee tables. Only the purge job deletes them, through `purge_role` (tech plan 10). Tech plan 9.3 lists DELETE only. The purge query also needs SELECT to find rows older than the cut-off, so `purge_role` gets SELECT as well.
- `audit_log` immutability is enforced twice: by grants here and by triggers in migration 0003 (AUDIT). The linter (BE-MIG-05) blocks any later grant that weakens it.

**Naming convention** (shared with `core.base.Base`): `pk_<table>`, `fk_<table>_<column>_<reftable>`, `uq_<table>_<column>`, `ck_<table>_<name>`, `ix_<table>_<columns>`.

**Expand then contract.** Release N adds columns and tables (expand) and keeps the old code working. Release N+1 removes what N no longer uses (contract), labelled and reviewed. This lets rollback be `TAG=<previous> docker compose up -d` without a schema rollback (tech plan 12.5). Backfills run inside the migration only when they are quick (tens of rows per day is the expected scale), otherwise as a separate task.

**Timestamps** are `timestamptz`. Enums are PostgreSQL enums created by helpers. `citext` for `users.username` and `users.email`.

**Purge cascade.** Foreign keys from `visits`, `time_corrections`, `alerts`, `notification_deliveries` and `appointment_schedule_history` to `appointments` use `ON DELETE CASCADE`. `audit_log.entity_id` has **no** foreign key.

**Edge cases**: a migration that fails halfway leaves nothing behind (single transaction, DDL is transactional in PostgreSQL), except `CREATE INDEX CONCURRENTLY`, which must be in its own migration file with `transaction_per_migration` disabled for that file.

## 9. Security, privacy and audit

- Least privilege as in the matrix. The application login cannot alter schema, cannot delete interviewee data and cannot modify or delete audit rows.
- Passwords for roles come from Docker secrets and are never stored in migration files or logs.
- Pre-migration dumps contain PII. They live on the encrypted disk, follow the 30-day backup retention (tech plan 10) and are not copied to developer machines.
- Migrations write no audit rows. Applying a migration in production is recorded by the deploy log (DevOps).

## 10. Testing requirements

- Empty database upgrade to head, repeated upgrade, `alembic check` for model drift.
- Grants matrix test as `app_rw`, `purge_role` and `readonly_ops` for each table in Section 8: allowed statements succeed, denied statements raise `InsufficientPrivilege`. Includes: `UPDATE audit_log` fails for every role, `DELETE FROM appointments` fails for `app_rw` and succeeds for `purge_role`.
- Linter tests with one bad migration per rule.
- Cascade test: deleting an appointment as `purge_role` removes its visit, alert, deliveries, corrections and history, and leaves `audit_log` rows untouched.
- Upgrade-over-data test for each migration after 0002.
- Pre-migration script test with a fake failing `pg_dump`.

## 11. Definition of Done

- [ ] All items in the Global Definition of Done in BE/SPEC.md Section 7.
- [ ] Migrations 0001 to 0008 exist, apply cleanly and pass the linter and grants matrix.
- [ ] `alembic check` is clean in CI.
- [ ] No `GRANT` to `PUBLIC` anywhere, no default privileges.
- [ ] Backup hook verified on staging, failure aborts the deploy.
- [ ] `BE/README.md` explains the workflow, role passwords and renumbering.

## 12. Open items and assumptions

- **Tech plan 9.3 differences, to confirm:** (a) `purge_role` also needs SELECT on the interviewee tables (the plan lists DELETE only); (b) `app_rw` has no direct INSERT on `audit_log` because writes go through the SECURITY DEFINER function `audit_insert()` (see AUDIT, the plan and the interfaces file say "INSERT and SELECT only"); (c) `readonly_ops` gets `pg_monitor` and no table SELECT on PII tables.
- Assumption: Alembic revision ids are sequential numbers, not hashes, so the ownership table stays readable.
- Assumption: no data migration of existing production data in release 1 (greenfield).
- Open (tech plan 19.7 and 12.7): point-in-time recovery with pgBackRest is an optional upgrade. The pre-migration `pg_dump` remains either way.
- Open: whether `migrator` should run as the Postgres superuser during bootstrap only. Proposed: a superuser creates the database, extensions and the `migrator` role once, then is not used again.
