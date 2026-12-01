# Settings (BE/app/settings/)

| Item | Detail |
|---|---|
| Module ID | SET |
| Path | BE/app/settings/ |
| Layer | Backend |
| Roadmap phase | 2 |
| Suggested skills | FastAPI, SQLAlchemy, Pydantic v2 |
| Status | Not started |

## 1. Purpose

Stores the small set of business tunables that TA may change without a deployment (alert grace, repeat interval, maximum repeats, office close time, late tolerance, WhatsApp to SMS fallback delay) and exposes them to the rest of the backend as typed values. It also serves `GET /settings` and `PATCH /settings` for the admin settings screen.

Recipient phone numbers for alerts are **not** settings. They are deployment configuration (see NOTIF). Do not add them here.

## 2. Traceability

| Source | What |
|---|---|
| BR-30 | Configurable grace period and repeat interval (defaults 15 and 15) |
| BRD 8 (Alert Rules) | Grace and repeat configurable |
| BRD 10 assumption 3 | Defaults acceptable and configurable |
| BR-10, open item #13 | Late tolerance (default 0) |
| BR-35 | Settings change is audited (`settings.update`) |
| techStack 7.6, 19.1 #2 | Keys, defaults, TA edits in UI, audited |
| API-CONTRACT 3.7 | Endpoints and value ranges |

## 3. Dependencies

- Needs: CORE (db, errors, config), MIG (extensions), AUTH (`require_role`, `get_current_user`), AUDIT (`audit.service.record`), USERS (FK `updated_by` to `users`).
- Used by: VISIT (`get_late_tolerance_min`), ALERT (`get_alert_settings` and `_sync`), NOTIF (`delivery_fallback_seconds`), reports (late tolerance, through VISIT), FE admin settings screen.

## 4. Folder contents

```
settings/
  SPEC.md
  __init__.py
  models.py        # AppSetting (table app_settings)
  registry.py      # SettingDef list: key, type, default, min, max, description
  schemas.py       # SettingsOut, SettingsPatch (extra="forbid")
  repository.py    # get_all, upsert_many
  service.py       # typed accessors, update, cache
  cache.py         # in-process TTL cache with invalidate()
  router.py        # GET /settings, PATCH /settings
  errors.py        # (none expected, uses ValidationFailed)
```

Migration: `0004_app_settings` (see MIG).

## 5. Scope

In scope: table, defaults seeding, registry, typed accessors, cache, the two endpoints, audit of changes.

Out of scope: alert recipient numbers (NOTIF, deployment config), any per-user preferences, feature flags, environment config (CORE).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-SET-01 | Registry of settings | `registry.py` with `SettingDef(key, value_type, default, min, max, description)` for exactly the six keys: `alert_grace_min` (int, default 15, 0 to 120), `alert_repeat_min` (int, 15, 1 to 120), `alert_max_repeats` (int, 8, 1 to 50), `office_close_time` (time `HH:MM`, `21:00`), `late_tolerance_min` (int, 0, 0 to 60), `delivery_fallback_seconds` (int, 45, 10 to 600). Ranges match API-CONTRACT 3.7 | Registry is the only place defaults and ranges are written. A unit test compares the registry to the contract table in 3.7 (parsed from `API-CONTRACT.md`) | CORE | S |
| BE-SET-02 | Table, model and migration | Table `app_settings(key text PK, value text NOT NULL, value_type text NOT NULL CHECK (value_type IN ('int','time')), updated_by uuid NULL REFERENCES users(id), updated_at timestamptz NOT NULL DEFAULT now())`. Migration `0004_app_settings` creates the table and seeds all six rows from the registry defaults (`INSERT ... ON CONFLICT DO NOTHING`). `models.AppSetting`. Grants: `app_rw` SELECT, INSERT, UPDATE. `readonly_ops` SELECT | `alembic upgrade head` on an empty DB yields six rows with the defaults. `app_rw` cannot DELETE | MIG-base | S |
| BE-SET-03 | Repository and typed service accessors | `repository.get_all(db)`, `upsert_many(db, items, actor_id)`. `service.get_alert_settings(db) -> AlertSettings`, `get_alert_settings_sync(db)`, `get_late_tolerance_min(db) -> int`, `get_all(db) -> dict` exactly as in MODULE-INTERFACES. `AlertSettings` is a frozen dataclass (`grace_min`, `repeat_min`, `max_repeats`, `office_close_time: datetime.time`, `delivery_fallback_seconds`). A row missing in the DB falls back to the registry default and logs a warning | Accessors return the right types. Deleting a row (as superuser in a test) still yields the default | BE-SET-01, BE-SET-02 | S |
| BE-SET-04 | In-process cache | `cache.py`: dictionary plus monotonic expiry, TTL 30 s, `get_or_load(loader)`, `invalidate()`. API accessors use the cache. `get_alert_settings_sync` used by the alert monitor takes `fresh=True` (bypasses the cache). `update` calls `invalidate()` after commit | After `PATCH /settings` the same process returns the new value immediately. Another process sees it within 30 s (documented). The monitor test proves a changed grace is used on the next tick | BE-SET-03 | S |
| BE-SET-05 | Pydantic schemas and validation | `SettingsOut` (all six keys, `office_close_time` as `"HH:MM"` string). `SettingsPatch` with `extra="forbid"`, every field optional, per-field `Field(ge=, le=)` from the registry, `office_close_time` validated by regex `^([01]\d\|2[0-3]):[0-5]\d$`. Empty body is a `VALIDATION_ERROR` | Out-of-range values give `422 VALIDATION_ERROR` with `fields.<key>`. Unknown key gives `VALIDATION_ERROR`. `"24:00"` and `"9:5"` rejected | BE-SET-01 | S |
| BE-SET-06 | Service `update` and audit | `service.update(db, patch, actor) -> SettingsOut`. In one transaction: lock the changed rows (`SELECT ... FOR UPDATE`), compute `{key: {"old": ..., "new": ...}}` for changed keys only, skip unchanged keys, upsert with `updated_by`, `updated_at`, and call `audit.service.record(action="settings.update", entity_type="settings", entity_id=<fixed UUID5 of "app_settings">, data={"changes": {...}})`. If nothing changed, return current values and write no audit row | Audit row holds old and new for each changed key and the actor. No audit row on a no-op patch. Concurrent patches of the same key serialise | BE-SET-03, BE-SET-05, AUDIT writer | M |
| BE-SET-07 | Router | `GET /settings` (any authenticated user), `PATCH /settings` (`require_role("ta")`). Response model `SettingsOut`. OpenAPI tags `settings` | Matches API-CONTRACT 3.7. Security `PATCH` returns `403 FORBIDDEN`. Anonymous returns `401` | BE-SET-06, AUTH | S |
| BE-SET-08 | Tests | See section 10 | All listed cases pass. Coverage of `service.py` 80% or higher | all above | S |

## 7. Interfaces

HTTP: `GET /settings`, `PATCH /settings` (API-CONTRACT 3.7).

Python (exactly as in MODULE-INTERFACES):

```python
@dataclass(frozen=True)
class AlertSettings: grace_min: int; repeat_min: int; max_repeats: int; office_close_time: time; delivery_fallback_seconds: int
async def get_alert_settings(db) -> AlertSettings
async def get_late_tolerance_min(db) -> int
def get_alert_settings_sync(db, *, fresh: bool = False) -> AlertSettings
```

`get_all(db) -> dict[str, int | str]` and `update(db, patch, actor)` are used by the router only.

## 8. Rules, validation and edge cases

- `office_close_time` is a wall-clock time in IST, stored as the text `HH:MM`. It is interpreted with `core.time.parse_ist_time`.
- Changes apply to **future** decisions only. They never rewrite stored alerts. A reduced grace period does not retroactively raise alerts for visits that were already inside their old window: the monitor simply evaluates the new threshold on its next tick (that is expected and documented for TA in the UI hint).
- Stored values are text. The accessor converts by `value_type`. A malformed stored value (manual DB edit) raises a logged error and falls back to the default, so the alert monitor never crashes on a bad setting.
- Settings changes made by TA take effect for the monitor on the next tick (30 s) because the monitor reads fresh.

## 9. Security, privacy and audit

- `GET`: any authenticated role (Security needs close time and tolerance for display). `PATCH`: TA only. CSRF required on `PATCH`.
- Audit action `settings.update`, `data = {"changes": {"alert_grace_min": {"old": 15, "new": 20}}}`. No PII.
- The table never holds secrets or phone numbers.

## 10. Testing requirements

Unit:
- Registry matches the contract table (parsed).
- Each key: boundary values accepted (min, max), min minus one and max plus one rejected.
- `office_close_time` accepts `00:00`, `21:00`, `23:59`. Rejects `24:00`, `21:60`, `9:00`, `21:00:00`.
- Cache TTL expiry and `invalidate()` (use `FrozenClock`).
- Malformed stored value falls back to default and logs.

Integration (real Postgres):
- Fresh migration seeds six rows.
- `PATCH` as TA changes the value, a second `GET` returns it, one audit row has old and new.
- `PATCH` with the same value writes no audit row.
- `PATCH` as Security is `403`. Anonymous is `401`. Missing CSRF is `403 CSRF_FAILED`.
- Two concurrent `PATCH` calls on the same key end with a consistent final value and two audit rows.
- Monitor sees a changed grace on the next tick (shared test with ALERT).

## 11. Definition of Done

- [ ] All tasks above merged with acceptance criteria ticked.
- [ ] Global DoD from [BE/SPEC.md](../../SPEC.md) section 7.
- [ ] `0004_app_settings` migration reviewed by the MIG owner.
- [ ] Contract section 3.7 and the registry are in sync (the unit test guards this).

## 12. Open items and assumptions

- `office_close_time` default `21:00` and `alert_max_repeats` default `8` are placeholders (techStack 19.3, BRD open item #11).
- Late tolerance default 0 (BRD open item #13).
- Other API workers can serve a stale value for up to 30 s after an update. If TA needs instant effect everywhere, add a Redis version key. Not planned.
- Contract note: `PATCH /settings` with no changed values returns `200` with current values (no `INVALID_STATE`). Not stated in the contract. Confirm.
