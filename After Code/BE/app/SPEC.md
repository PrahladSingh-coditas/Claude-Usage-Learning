# Application shell (BE/app/)

| Item | Detail |
|---|---|
| Module ID | APP |
| Path | BE/app/ (plus `BE/pyproject.toml`, `BE/Dockerfile`, `BE/gunicorn.conf.py`, `BE/Makefile`) |
| Layer | Backend |
| Roadmap phase | 0 Foundations |
| Suggested skills | FastAPI, ASGI middleware, Docker multi-stage builds, Gunicorn/Uvicorn, OpenAPI |
| Status | Not started |

## 1. Purpose

APP is the thin shell that turns the backend modules into one running service: the FastAPI app factory, the ASGI middleware stack, the global error handling, router registration under `/api/v1`, the health and metrics endpoints at the root, the OpenAPI export that the frontend builds its types from, and the container image. It contains no business logic. It also owns the project scaffold (tooling, lint rules, package layout) that every other backend module follows.

## 2. Traceability

- BRD: Section 9 (responsive web app, HTTPS, role-based access, availability), BR-01 and BR-15 (only authenticated TA and Security users; no public data routes).
- Tech plan: 4.3 (request flow), 5.1 (module layout), 5.4 (conventions, error envelope, OpenAPI in dev only), 8.1 (CSRF), 8.5 (hardening), 12.2 and 12.3 (containers, Nginx), 13 (`/healthz`, `/readyz`, metrics).
- Contract: API-CONTRACT.md Section 1 (conventions, error envelope), 3.9 (health).

## 3. Dependencies

- Needs: CORE (config, db, errors, logging, metrics, events, `core.deps`), AUTH (`require_csrf`, session loading) for the CSRF wiring, WORKER (same image runs Celery).
- Used by: every module (their routers are registered here), the frontend (OpenAPI file), DevOps (image, health endpoints, metrics port).

## 4. Folder contents

```
BE/
  pyproject.toml            # dependencies, ruff, mypy (strict), pytest, import-linter config
  uv.lock (or requirements*.txt)  # pinned lock file, hashes
  Makefile                  # make dev | lint | typecheck | test | openapi | migrate | seed
  Dockerfile                # multi-stage, non-root
  gunicorn.conf.py          # workers, timeouts, logging, worker class
  .env.example              # every config key, no secrets
  openapi.json              # exported contract artifact consumed by FE (CI keeps it in sync)
  scripts/export_openapi.py
  app/
    __init__.py
    main.py                 # create_app(), module-level `app = create_app()`
    api_v1.py               # builds the /api/v1 APIRouter from module routers
    middleware.py           # pure-ASGI middleware: request id, access log + metrics, no-store, proxy headers
    handlers.py             # exception handlers -> error envelope
    health.py               # /healthz, /readyz
    py.typed
```

## 5. Scope

In scope: scaffold and tooling, app factory and lifespan, middleware, exception handlers, router registration, health and metrics endpoints, OpenAPI export, Dockerfile and Gunicorn config, import-boundary lint.

Out of scope: any endpoint of a business module (their own specs), CSRF and session logic (AUTH), Celery app (WORKER), Compose, Nginx and CI pipeline files (DevOps `deploy/`), migrations (MIG).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-APP-01 | Project scaffold and tooling | Create `BE/pyproject.toml` (Python 3.12, FastAPI, Uvicorn, Gunicorn, uvicorn-worker, Pydantic v2, pydantic-settings, SQLAlchemy 2, psycopg 3, Alembic, Celery 5, redis, structlog, argon2-cffi, zxcvbn, httpx, tenacity, slowapi, prometheus-client, prometheus-fastapi-instrumentator, typer, XlsxWriter, WeasyPrint). Dev group: pytest, pytest-asyncio, testcontainers, freezegun, ruff, mypy, bandit, pip-audit, import-linter. Pinned lock file with hashes. `Makefile` targets used by CI: `lint` (ruff check, ruff format --check), `typecheck` (mypy --strict app), `test`, `audit` (bandit, pip-audit). `.env.example` listing every key from CORE config. Pre-commit config (ruff, mypy, gitleaks). Create all package folders with empty `__init__.py` | `make lint typecheck test` run green on the empty skeleton. Fresh clone to running `make dev` in under 10 minutes using the README steps | none | M |
| BE-APP-02 | Import-boundary lint | Add `import-linter` contracts in `pyproject.toml`: (1) `router` may import `service` and `schemas` of its own module only, never `repository` or `models`; (2) a module may import another module only through its `service`, `schemas`, `deps` or `errors`, never its `repository` or `models` (explicit allow-list for Alembic metadata imports in `migrations/env.py`); (3) `core` imports no business module (see CORE 12 for the one `core.deps` exception handled with a lazy import); (4) `app.main` is imported by nobody. Run as part of `make lint` | A deliberately bad import (a router importing `repository`) fails `make lint` with the contract name. The skeleton passes | BE-APP-01 | S |
| BE-APP-03 | App factory and lifespan | `app/main.py`: `create_app(settings=None) -> FastAPI`. Sets title, version (from package metadata), `docs_url`, `redoc_url`, `openapi_url` enabled only when `settings.env != "production"` (task BE-APP-08 relies on a script that can still build the schema when disabled). Lifespan: configure logging (CORE), create the async engine and Redis client and store them on `app.state`, register Prometheus instrumentation, dispose on shutdown. `app = create_app()` at module level for Gunicorn | `GET /openapi.json` returns 200 in `env=dev` and 404 in `env=production`. App starts and stops cleanly with no leaked connections (test with testcontainers). `create_app` accepts overridden settings so tests can build isolated apps | BE-APP-01, BE-CORE-01, BE-CORE-02, BE-CORE-10 | M |
| BE-APP-04 | ASGI middleware stack | `app/middleware.py`, **pure ASGI classes, not `BaseHTTPMiddleware`** (it buffers responses and breaks SSE). Order, outermost first: (1) `ProxyHeadersMiddleware` that trusts `X-Forwarded-For` and `X-Forwarded-Proto` only from the Nginx container network (config `TRUSTED_PROXIES`), (2) `RequestIdMiddleware` (accept a valid incoming `X-Request-ID` up to 64 chars of `[A-Za-z0-9-]`, else generate; set the logging context var from CORE; echo on every response, including errors), (3) `AccessLogMiddleware` (one structlog line per request: method, route template, status, duration ms, user id if known, request id. **No query string, no body**) and request metrics hook, (4) `NoStoreMiddleware` (`Cache-Control: no-store` on every response under `/api`) | Every response carries `X-Request-ID`. A request with a forged `X-Forwarded-For` from an untrusted peer is ignored. Access log lines contain no query string and no PII. SSE stream keeps flowing (test with a streaming endpoint) | BE-APP-03, BE-CORE-10 | M |
| BE-APP-05 | Exception handlers | `app/handlers.py`. Register handlers that render the contract envelope `{ "error": { code, message, fields?, details? } }`: `AppError` and subclasses (CORE) use their own code and status; `RequestValidationError` becomes `VALIDATION_ERROR` 422 with `fields` (strip the leading `body` or `query` from `loc`, join the rest with dots, one message per field, never echo the submitted value because it can be PII); Starlette `HTTPException` 404 becomes `NOT_FOUND`; any other `HTTPException` keeps its status with a mapped code; unhandled `Exception` becomes `INTERNAL_ERROR` 500 with `details.request_id`, full traceback logged, no internals in the response. `RateLimitExceeded` (slowapi) becomes `RATE_LIMITED` 429 with `Retry-After` | One test per code path produces the exact envelope. A validation error never contains the submitted values. A 500 response contains no stack trace or SQL. Naive-timestamp input yields `VALIDATION_ERROR` | BE-APP-03, BE-CORE-05 | M |
| BE-APP-06 | Router registration, CSRF wiring | `app/api_v1.py` builds `APIRouter(prefix="/api/v1")` and includes module routers in this order: auth, users, appointments, visits (prefix `/gate`), alerts (includes `/stream/alerts`), reports, settings, audit. Modules that are not built yet are skipped through a guarded import list so Phase 0 runs. The `/api/v1` router is created with the global dependency `Depends(core.deps.require_csrf)`. `require_csrf` only enforces when the request method is unsafe **and** a session cookie is present, so public endpoints (login, signup, forgot password) keep working and unauthenticated calls still get `UNAUTHENTICATED` from the auth dependency. Reject unsafe requests whose `Content-Type` is not `application/json` (when a body is present) with `VALIDATION_ERROR` to close form-post CSRF | A POST with a session cookie and no `X-CSRF-Token` returns `CSRF_FAILED`. A POST to `/auth/login` without a token succeeds. Route table snapshot test lists every path in API-CONTRACT.md Section 3 with the right method (fails if a contract route is missing once its module exists) | BE-APP-03, BE-APP-05, BE-AUTH-06 | M |
| BE-APP-07 | Health and metrics endpoints | `app/health.py`: `GET /healthz` returns `{ "status": "ok" }` with no dependency checks. `GET /readyz` runs `SELECT 1` on Postgres and `PING` on Redis with a 2 s timeout each and returns 200 or 503 with `{ "status": "...", "checks": { "postgres": bool, "redis": bool } }`. Both are mounted at the root, not under `/api/v1`, and need no auth. `GET /metrics` (Prometheus exposition, from CORE metrics) is mounted at the root and is **not** proxied by Nginx (internal Prometheus network only; assert in a note in `deploy/`) | `/readyz` returns 503 within 3 s when Postgres is stopped (integration test). `/healthz` stays 200 | BE-APP-03, BE-CORE-11 | S |
| BE-APP-08 | OpenAPI export and drift check | `scripts/export_openapi.py` builds the app with `env=dev` and writes `BE/openapi.json` (sorted keys, stable). Every route has an `operation_id` equal to a stable name (for example `appointments_create`) so the generated frontend client does not change names between runs. Set response models for every status in the contract, including the error envelope as a shared `ErrorResponse` schema. CI job `openapi-check` fails if the committed file differs from a fresh export | `make openapi` is deterministic (two runs, identical bytes). FE `openapi-typescript` runs on the file without errors. Removing a field from a response model changes the file and fails CI until committed | BE-APP-06 | S |
| BE-APP-09 | Dockerfile and Gunicorn config | `BE/Dockerfile`: stage 1 builder (pinned `python:3.12-slim-bookworm` digest) installs the lock file into `/opt/venv`; stage 2 runtime installs only OS libraries needed by WeasyPrint (`libpango-1.0-0`, `libpangoft2-1.0-0`, `libharfbuzz0b`, `fonts-dejavu-core`) and `tzdata`, copies the venv and `app/`, `migrations/`, `alembic.ini`, creates user `ivms` (uid 10001), `USER ivms`, no shell tools beyond the base. `gunicorn.conf.py`: `worker_class = "uvicorn_worker.UvicornWorker"`, `workers` from `WEB_CONCURRENCY` (default 2, max 4), `bind 0.0.0.0:8000`, `timeout 60`, `graceful_timeout 30`, `keepalive 75`, `forwarded_allow_ips` from `TRUSTED_PROXIES`, access log disabled (the app logs), `PROMETHEUS_MULTIPROC_DIR=/tmp/prom` created on start and cleaned. Image `HEALTHCHECK` calls `/healthz`. Same image is used by `worker`, `beat`, `migrate` (command overrides only). Secrets are never copied into the image | `docker build` succeeds, image runs as non-root, `docker run ... /healthz` is 200, Trivy scan has no high or critical findings in our layers. An SSE connection survives longer than the Gunicorn `timeout` (proves the worker class does not kill idle streams) | BE-APP-03 | M |
| BE-APP-10 | Developer README and runbook stub | `BE/README.md` (not a spec): prerequisites, `make dev`, env file, running tests, how to add a module (copy the standard module folder from BE/SPEC.md Section 5), how to regenerate OpenAPI, where secrets come from | A new developer follows it and runs the test suite without help | BE-APP-01 | S |

## 7. Interfaces

| Item | Detail |
|---|---|
| `create_app(settings: Settings \| None) -> FastAPI` | Factory used by tests and Gunicorn |
| `app.api_v1.api_router` | The assembled `/api/v1` router |
| `GET /healthz`, `GET /readyz`, `GET /metrics` | Root-level, unauthenticated, internal use only (contract 3.9) |
| `BE/openapi.json` | Artifact consumed by FE type generation |
| Container entry points | `gunicorn -c gunicorn.conf.py app.main:app` (api), `celery -A app.worker worker ...` (worker), `celery -A app.worker beat` (beat), `alembic upgrade head` (migrate) |
| Request ID | Header `X-Request-ID` in and out. Context var `request_id` available to logging and to `INTERNAL_ERROR.details` |

## 8. Rules, validation and edge cases

- Middleware must be pure ASGI. Streaming responses (`/stream/alerts`) must never be buffered.
- Error envelope is the only error format. No handler may return FastAPI's default `{"detail": ...}`.
- `fields` keys use request field names with dot notation for nested objects (`interviewee.phone`).
- The `/api/v1` prefix applies to everything except `/healthz`, `/readyz`, `/metrics` and the OpenAPI docs routes.
- CSRF enforcement happens before the endpoint runs and before the body is parsed into models, so a CSRF failure never leaks validation details.
- Unsafe methods require `Content-Type: application/json` when a body is present. Action endpoints with no body are allowed.
- Request body size is limited by Nginx (1 MB). The app also rejects bodies over 1 MB (defence in depth).
- Time: the app never reads the wall clock directly. Request duration uses a monotonic timer.
- Config validation failure at startup must stop the process with a clear message listing the missing keys (no partial start).

## 9. Security, privacy and audit

- No auth logic here. The shell applies the global CSRF dependency and forwards the request ID.
- Access logs carry no query string, body, cookie or header values other than the request ID.
- `/metrics` and docs are never exposed through Nginx. OpenAPI docs are disabled in production.
- No audit rows are written by APP.
- The Docker image runs as a non-root user, has no compilers in the runtime stage, and contains no secrets.

## 10. Testing requirements

- Unit: request-id validation (good, too long, bad characters), proxy header trust, error handler outputs for each code path, validation `fields` mapping for nested and list fields.
- Integration (testcontainers): `/readyz` with Postgres or Redis down, lifespan startup and shutdown, CSRF dependency with and without a session cookie.
- Streaming test: a test endpoint that yields chunks stays unbuffered through the full middleware stack.
- Contract: route-table snapshot against API-CONTRACT.md Section 3, and OpenAPI determinism test.
- Docker: image build, non-root user check, `/healthz` smoke test in CI.

## 11. Definition of Done

- [ ] All items in the Global Definition of Done in BE/SPEC.md Section 7.
- [ ] Middleware is pure ASGI and the streaming test passes.
- [ ] Every error path returns the contract envelope with `X-Request-ID`.
- [ ] `/healthz`, `/readyz`, `/metrics` work and are not reachable through the Nginx `/api/` location.
- [ ] `BE/openapi.json` is committed and the CI drift check is green.
- [ ] Image builds, runs non-root, passes Trivy for our layers.
- [ ] `make lint typecheck test` is green and import-linter contracts are enforced.

## 12. Open items and assumptions

- Assumption: `uvicorn-worker` (the maintained home of `UvicornWorker`) is used with Gunicorn. If the team prefers plain Uvicorn with multiple processes, only `gunicorn.conf.py` changes.
- Assumption: the lock file tool (uv or pip-tools) is a team choice. Pin hashes either way.
- **Contract gap:** the error envelope in API-CONTRACT.md 1.1 shows only `code`, `message`, `fields`, but several codes in 1.2 refer to `error.details` (`status`, `locked_until`, `request_id`). `details` should be added to the envelope definition. This spec assumes `details` is an optional object.
- **Contract gap:** no code is defined for HTTP 405, 413 and 415. This spec maps 405 and unknown routes to `NOT_FOUND`, 413 and 415 to `VALIDATION_ERROR`. Confirm or add codes.
- **Interface gap:** `core.deps.require_csrf` is implemented by AUTH. The shell wires it globally, see CORE 12 and AUTH for the lazy import.
- The pure-ASGI rule and the global CSRF dependency are additions to the tech plan (4.3 and 8.1 describe the behaviour, not the mechanism).
