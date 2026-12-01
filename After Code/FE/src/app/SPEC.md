# App shell, routing and project scaffold (FE/src/app/)

| Item | Detail |
|---|---|
| Module ID | APP |
| Path | `FE/src/app/` (plus the project root files in `FE/`: `package.json`, `vite.config.ts`, `tsconfig*.json`, `Dockerfile`, lint and format config) |
| Layer | Frontend |
| Roadmap phase | 0 (foundations). Guards and shell are completed in phase 1 |
| Suggested skills | React 18/19, Vite, TypeScript strict, React Router, TanStack Query, Docker multi-stage builds |
| Status | Not started |

## 1. Purpose

APP owns everything that is not a feature: the Vite + TypeScript scaffold, the providers, the route table, the role guards, the application shell (header and navigation), the Security layout that hosts the live alert plumbing, the error and not-found pages, session-expiry handling, the OpenAPI type generation script and the Docker build stage that produces the static assets served by Nginx.

It contains **no business logic**. It decides which screen is shown to which role and what happens when the session ends. The server RBAC is the real control (tech plan 11.2). The guards here are for usability.

## 2. Traceability

| Reference | How |
|---|---|
| BR-01, BR-15 | Only login, signup, verify, forgot and reset routes are public. No interviewee route exists |
| BR-16, BR-18 | Public routes for signup, verify-email, forgot-password, reset-password (pages are in AUTH) |
| BR-23 | TA routes are shared. No per-owner routing |
| NFR Platform, Usability | Responsive shell, mobile-first. Security routes get the Security layout |
| NFR Privacy | No PII in routes or query strings. `next` parameter is validated |
| Tech plan 8.1 | CSRF and session behaviour on expiry |
| Tech plan 11.1 to 11.3 | Routes, layout, role-guarded routes, API types generated from OpenAPI |
| Tech plan 12.2, 12.3 | The static build is served by the Nginx image. Same origin, so no CORS |
| Tech plan 15 | npm scripts used by the CI stages lint, test, build |

## 3. Dependencies

- **Needs:** STYLE (Tailwind entry css), UI (Toaster, Button), API (`onUnauthenticated`, `setCsrfToken`, `clearSession`, `queryKeys`, retry policy), TIME (not directly), AUTH (`useSession`, auth pages), SSE (`useAlertStream`), ALERT (`AlertBanner`, `ConnectionIndicator`, `AlertSoundToggle`), the feature page exports (`AppointmentPages`, `GatePages`, `AdminPages`, `ReportPages`).
- **Used by:** every module. APP is the host.
- Until a feature module ships, its route renders a placeholder (`ComingSoonPage`) so the guards and shell can be tested in phase 0 and 1.

## 4. Folder contents

```
FE/
  package.json              # scripts: dev, build, preview, lint, format, format:check, typecheck, test, api:types, api:types:check
  vite.config.ts            # react plugin, @ alias, dev proxy /api, build target, no sourcemaps in production artefact
  tsconfig.json             # strict, noUncheckedIndexedAccess, paths { "@/*": ["src/*"] }
  tsconfig.node.json
  eslint.config.js          # flat config (see FE-APP-02)
  .prettierrc.json  .prettierignore  .editorconfig
  .nvmrc                    # pinned Node LTS
  .env.example              # VITE_ variables only, no secrets
  index.html                # lang="en", viewport meta, title, no inline scripts
  Dockerfile                # stage "web-build" produces /app/dist (see FE-APP-13)
  scripts/export-api-types.mjs
  src/
    main.tsx                # createRoot, <AppProviders/>
    app/
      AppProviders.tsx      # QueryClientProvider, RouterProvider, Toaster
      queryClient.ts        # QueryClient with defaults and global error handling
      routes.tsx            # route table, lazy loaded features
      guards/
        RequireAuth.tsx
        RequireRole.tsx
        PublicOnly.tsx
        redirects.ts        # sanitizeNext(), homePathFor(role)
      layout/
        AppShell.tsx        # header, nav, user menu, <Outlet/>
        SecurityLayout.tsx  # mounts useAlertStream, AlertBanner, ConnectionIndicator, sound toggle
        navItems.ts         # nav definition per role
        UserMenu.tsx
      pages/
        NotFoundPage.tsx
        ForbiddenPage.tsx
        ComingSoonPage.tsx  # placeholder, removed when features land
        BootSplash.tsx      # shown while /auth/me is loading
      ErrorBoundary.tsx
      session-expiry.ts     # registers onUnauthenticated, clears caches, redirects
      config.ts             # typed access to import.meta.env
```

## 5. Scope

**In scope**

- Scaffold, tooling, scripts, tsconfig paths, ESLint and Prettier setup, Vitest config.
- OpenAPI type generation script and its CI drift check.
- Providers, QueryClient defaults, route table, guards, shell, layouts, error and not-found pages.
- Session-expiry handling and forced password change redirect.
- Dockerfile build stage for the static assets and the Vite dev proxy.

**Out of scope**

- Page content of any feature (AUTH, APPT, GATE, ALERT, ADMIN, REPORT).
- The fetch client and CSRF handling (API module).
- Nginx configuration, certificates, CSP headers (deploy team). APP lists the constraints it needs in section 12.
- Tailwind tokens and print styles (STYLE).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| FE-APP-01 | Vite + React + TypeScript scaffold | Create `FE/` with Vite, React and `typescript` in strict mode (`strict`, `noUncheckedIndexedAccess`, `noImplicitOverride`, `exactOptionalPropertyTypes` off unless the team agrees). Path alias `@/*` to `src/*` in both `tsconfig.json` and `vite.config.ts`. `index.html` with `lang="en"`, viewport meta (`width=device-width, initial-scale=1`), `<title>Interview Visitor Management</title>`, no inline script. Pin Node in `.nvmrc`. Commit the lock file. `build.sourcemap = false` for the production artefact. `build.target` = `es2022` | `npm run dev` serves a blank page. `npm run build` produces `dist/` with hashed assets. `tsc --noEmit` passes. No inline `<script>` in the built `index.html` (CSP check: `grep -c "<script>" dist/index.html` is 0 for inline bodies) | none | M |
| FE-APP-02 | Lint, format and test tooling | ESLint flat config: `typescript-eslint` (type-aware), `react-hooks`, `jsx-a11y`, `import` ordering. Custom `no-restricted-imports`: (a) `@radix-ui/*` only inside `src/components/ui/`; (b) features cannot import from another feature's internals (only its `index.ts`); (c) `src/lib/time` is the only place allowed to call `toLocaleString`, `toLocaleDateString`, `toLocaleTimeString`, `Intl.DateTimeFormat` (via `no-restricted-properties` or `no-restricted-syntax`); (d) `dangerouslySetInnerHTML` banned. Prettier with `prettier-plugin-tailwindcss`. Vitest config with jsdom, `@testing-library/jest-dom`, setup file `tests/setup.ts` (owned by TEST, referenced here). Scripts: `lint`, `format:check`, `typecheck`, `test` | `npm run lint` fails on a deliberately added `toLocaleString` call outside `lib/time`. `npm run format:check`, `typecheck`, `test` run and pass on the empty scaffold | FE-APP-01 | S |
| FE-APP-03 | Environment config and Vite dev proxy | `src/app/config.ts` reads `import.meta.env` and exposes `config.appName`, `config.apiBase` (default `/api/v1`), `config.isDev`. `.env.example` lists `VITE_APP_NAME`, `VITE_DEV_API_TARGET` (default `http://localhost:8000`). Dev proxy: `/api` to `VITE_DEV_API_TARGET`, `changeOrigin: false`, and the SSE path must not be buffered or timed out in dev (`proxy.timeout = 0`, `proxyTimeout = 0`). A unit test asserts no `VITE_` variable name contains `KEY`, `SECRET`, `PASSWORD` or `TOKEN` | `npm run dev` proxies `/api/v1/auth/me` to a running backend. Browser sees a same-origin request (no CORS headers needed). `config.ts` has no secret | FE-APP-01 | S |
| FE-APP-04 | OpenAPI type generation script | `scripts/export-api-types.mjs` runs `openapi-typescript` and writes `src/lib/api/generated/schema.d.ts`. Input order: `OPENAPI_FILE` env (path to an exported `openapi.json`), else `OPENAPI_URL` (default `http://localhost:8000/openapi.json`). npm scripts: `api:types` (generate) and `api:types:check` (generate to a temp file and fail if it differs from the committed file). The generated file is **committed** so that frontend work does not need a running backend. Header comment "generated, do not edit". ESLint and Prettier ignore the file | Running `npm run api:types` against the sample `openapi.json` produces a file that `tsc` accepts. `api:types:check` exits non-zero when the schema changed and the file was not regenerated. Both scripts documented in the `FE/` README section of this spec | FE-APP-01 | S |
| FE-APP-05 | CI hooks for the frontend | Provide the exact commands the GitLab jobs call (lint stage: `npm ci`, `npm run lint`, `npm run format:check`, `npm run typecheck`, `npm run api:types:check`; test stage: `npm test -- --run`; build stage: `npm run build`; scan stage: `npm audit --omit=dev --audit-level=high`). Add a bundle-size check script `scripts/check-bundle-size.mjs` that fails if the initial JS (gzip) exceeds the budget in section 8 | A local run of the five commands succeeds. The size check fails when a 1 MB dummy import is added | FE-APP-02, FE-APP-04 | S |
| FE-APP-06 | AppProviders and QueryClient | `queryClient.ts`: `defaultOptions.queries` = `{ staleTime: 0, refetchOnWindowFocus: true, retry: shouldRetry (from lib/api), gcTime: 5 min }`, `mutations: { retry: false }`. `QueryCache` and `MutationCache` `onError` handlers: if error is `ApiError` with code `PASSWORD_CHANGE_REQUIRED`, navigate to `/change-password`; if `INTERNAL_ERROR` show a toast "Something went wrong. Reference: <requestId>". Per-call `meta: { silent: true }` suppresses the toast. `AppProviders.tsx` composes `QueryClientProvider`, `RouterProvider` (`createBrowserRouter`), `Toaster` (from UI), and `ErrorBoundary`. React `StrictMode` on in `main.tsx` | App renders with providers. Throwing in a child shows the ErrorBoundary fallback. A mocked `PASSWORD_CHANGE_REQUIRED` rejection navigates to `/change-password`. Mutations are never retried | FE-APP-01, API (client, retry policy), UI (Toaster) | M |
| FE-APP-07 | Route table | `routes.tsx` builds the routes from FE/SPEC.md Section 5. Feature routes are `React.lazy` imports of `AppointmentPages`, `GatePages`, `AdminPages`, `ReportPages`, auth pages, with a `Suspense` fallback `LoadingState`. Structure: `PublicOnly` (login, signup, verify-email, forgot-password, reset-password) is **not** wrapped for `/verify-email` and `/reset-password` (a logged-in user can open an email link, see 8.3); `RequireAuth` wraps everything else; `/change-password` is under `RequireAuth` but skips the forced-change redirect; `RequireRole roles={['ta']}` wraps `/appointments*`, `/admin/*`, `/alerts`; `RequireRole roles={['security']}` wraps `/gate*` inside `SecurityLayout`; `/reports/*` allows both. `/` renders `<Navigate>` to `homePathFor(role)`. `*` renders `NotFoundPage`. Export `ROUTES` constants (path builders such as `ROUTES.appointment(id)`) used by all features so paths are not hard coded | Every row of the route table is reachable by the right role and shows `ForbiddenPage` for the wrong role. Unknown path shows `NotFoundPage`. `/` redirects TA to `/appointments` and Security to `/gate`. Placeholders render for features not yet built. A test iterates over the route table and role matrix | FE-APP-06, FE-APP-08 | M |
| FE-APP-08 | Guards: RequireAuth, RequireRole, PublicOnly | `RequireAuth`: reads `useSession()`. While loading render `BootSplash`. Unauthenticated: `<Navigate to="/login?next=<encoded path+search>" replace>`. If `user.must_change_password` and the path is not `/change-password`, redirect to `/change-password`. `RequireRole({ roles })`: renders `ForbiddenPage` in place (no redirect, URL stays) when the role is not allowed. `PublicOnly`: if authenticated, `<Navigate to={homePathFor(role)}>`. `redirects.ts`: `sanitizeNext(next)` accepts only a string starting with a single `/` and not `//`, not containing `:` before the first `/`, and not `/login`; otherwise returns `null`. Used by AUTH after login | All guard cases below pass in tests: loading, unauthenticated, wrong role, forced password change, authenticated visiting `/login`, malicious `next` values (`//evil.com`, `https://evil.com`, `/\evil.com`, `javascript:alert(1)`) are ignored | FE-APP-06, AUTH (`useSession`) | M |
| FE-APP-09 | Session-expiry handling | `session-expiry.ts` registers `onUnauthenticated` from the API module. On a `401 UNAUTHENTICATED` from any non-auth endpoint: clear the query cache (`queryClient.clear()`), call `clearSession()`, show a toast "Your session has ended. Please sign in again.", navigate to `/login?next=<current path>`. Debounced so several parallel 401s cause one redirect. On `window` `focus` and on `visibilitychange` to visible, if a session was present, refetch `queryKeys.me` (silent) so an expired session is noticed when the user returns. On logout (`useLogout`) the same cache clearing runs | After the mock server returns 401 on any API call, the user lands on `/login` with the `next` path kept and no stale data remains in the cache. Three simultaneous 401s produce one toast and one navigation | FE-APP-06, API (FE-API-04) | S |
| FE-APP-10 | AppShell, navigation and user menu | `AppShell`: skip link ("Skip to main content") as first focusable element, `<header>` with app name, role-based `<nav aria-label="Main">`, `UserMenu` (full name, role, Change password link, Sign out). `navItems.ts`: **TA**: Appointments (`/appointments`), New appointment (`/appointments/new`), Alerts (`/alerts`, read-only), Reports (Daily log, Export), Admin (Security users, TA approvals, Settings). **Security**: Gate (`/gate`), Inside (`/gate/inside`), Alerts (`/gate/alerts`), Reports (Daily log, Export). Mobile: nav collapses to a `Sheet` opened by a menu button (44 px). Active route has `aria-current="page"`. TA approvals shows a count badge only if the ADMIN feature exposes one (optional, not required in v1). Main region `<main id="main" tabIndex={-1}>` | Nav shows only items for the role. Keyboard: skip link works, menu is reachable, Esc closes the mobile sheet. At 360 px there is no horizontal scroll. `axe` clean | FE-APP-08, UI, STYLE | M |
| FE-APP-11 | SecurityLayout | Wraps the Security routes (`/gate`, `/gate/inside`, `/gate/alerts`) and also `/reports/*` when the role is Security. Mounts `useAlertStream()` **once**, renders `AlertBanner` (persistent, cannot be dismissed while an alert is open), `ConnectionIndicator` ("Live", "Reconnecting", "Polling") and `AlertSoundToggle` in a sticky top area under the header. The stream hook is mounted only when `role === 'security'` (TA gets 403 from the endpoint). Layout keeps the banner visible on every Security screen | On a Security route, the banner area and indicator are present. On a TA route, no `EventSource` is created (asserted in test with the fake EventSource). Navigating between Security routes does not close and reopen the stream | FE-APP-10, SSE (FE-SSE-01), ALERT | S |
| FE-APP-12 | Error boundary and status pages | `ErrorBoundary`: class component with `componentDidCatch` that logs only the error name and message (no props, no PII) to the console in dev. Fallback: "Something went wrong" with a Reload button and the build version. `NotFoundPage` with a link to the home path. `ForbiddenPage`: "You do not have access to this page" with a link home. `BootSplash`: accessible spinner (`role="status"`) | Each page renders and passes `axe`. ErrorBoundary resets when the route changes | FE-APP-06 | S |
| FE-APP-13 | Dockerfile stage for static assets | `FE/Dockerfile` multi-stage: `FROM node:<pinned LTS>-alpine AS web-build`, `npm ci`, `npm run build`, output at `/app/dist`. The deploy team's Nginx image copies `--from=web-build /app/dist` to `/usr/share/nginx/html`. Optional final stage `web-static` (`FROM scratch`, `COPY /app/dist /dist`) so the artefact can also be pulled by CI. Build as non-root user, pinned base image digests, `.dockerignore` (node_modules, dist, tests). Build args: none that carry secrets. Build version injected as `VITE_BUILD_VERSION` from `CI_COMMIT_SHORT_SHA` | `docker build --target web-build .` succeeds and `dist/index.html` plus hashed assets exist. Image has no `.env` and no source maps. Trivy scan shows no high or critical findings in the build stage inputs | FE-APP-01 | S |
| FE-APP-14 | Performance budget and code splitting | Route-level `React.lazy` already in FE-APP-07. Add `manualChunks` for `react`, `react-router`, `@tanstack/react-query` vendor chunk. Verify `date-fns-tz`, `xlsx`-like libraries are not bundled (exports are server side). Document the budget in section 8 | `npm run build` output under budget. The initial route loads without fetching feature chunks of other roles | FE-APP-07 | S |

## 7. Interfaces

**Exports** (from `FE/MODULE-INTERFACES.md` Section 5; names are fixed):

| Name | Signature or behaviour |
|---|---|
| `AppProviders` | `() => JSX.Element`. The only thing `main.tsx` renders |
| `routes.tsx` | `export const router`, `export const ROUTES` (path constants and builders) |
| `RequireAuth` | Layout route element. Redirects to login, forces password change |
| `RequireRole` | `({ roles: Role[] }) => JSX.Element`. Renders `ForbiddenPage` in place when not allowed |
| `PublicOnly` | Layout route element. Redirects authenticated users home |
| `AppShell` | Layout route element with `<Outlet/>` |
| `SecurityLayout` | Layout route element with `<Outlet/>` plus banner, indicator, sound toggle, stream |
| `ErrorBoundary`, `NotFoundPage`, `ForbiddenPage` | As named |
| `homePathFor(role)` | `ta` returns `/appointments`, `security` returns `/gate` |
| `sanitizeNext(next)` | Returns a safe in-app path or `null` |

**Consumes:** `useSession()` (AUTH), `onUnauthenticated`, `clearSession`, `shouldRetry`, `queryKeys` (API), `useAlertStream` (SSE), `AlertBanner`, `ConnectionIndicator`, `AlertSoundToggle` (ALERT), `Toaster` (UI).

## 8. Rules, validation and edge cases

**Route table** (source: FE/SPEC.md Section 5):

| Route | Guard | Layout | Element |
|---|---|---|---|
| `/login`, `/signup`, `/forgot-password` | `PublicOnly` | none | AUTH pages |
| `/verify-email`, `/reset-password` | none (works logged in or out) | none | AUTH pages |
| `/change-password` | `RequireAuth` (no forced redirect) | `AppShell` | AUTH page |
| `/appointments`, `/appointments/new`, `/appointments/:id`, `/appointments/:id/edit` | `RequireAuth`, `RequireRole ta` | `AppShell` | APPT pages |
| `/admin/security-users`, `/admin/ta-approvals`, `/admin/settings` | `RequireAuth`, `RequireRole ta` | `AppShell` | ADMIN pages |
| `/alerts` | `RequireAuth`, `RequireRole ta` | `AppShell` | ALERT read-only list |
| `/gate`, `/gate/inside`, `/gate/alerts` | `RequireAuth`, `RequireRole security` | `AppShell` + `SecurityLayout` | GATE and ALERT pages |
| `/reports/daily-log`, `/reports/export` | `RequireAuth`, roles `ta` and `security` | `AppShell` (+ `SecurityLayout` for Security) | REPORT pages |
| `/` | `RequireAuth` | none | `<Navigate to={homePathFor(role)}>` |
| `*` | none | none | `NotFoundPage` |

**Guard behaviour**

1. Session bootstrap: `useSession()` calls `GET /auth/me` once at start. A 401 here is the normal "not signed in" state and must **not** trigger the expiry toast (API option `skipAuthRedirect`).
2. `next` is only used after login. It is validated by `sanitizeNext`. If invalid, go to `homePathFor(role)`.
3. Forced password change: while `must_change_password` is true, every route except `/change-password` redirects there. The server also blocks other endpoints with `PASSWORD_CHANGE_REQUIRED`, and the global mutation and query error handler redirects on that code as a second line of defence.
4. A wrong-role visit shows `ForbiddenPage` and does not redirect, so a shared link shows a clear message.
5. Security idle sessions are long by design (tech plan 8.1). The 12 hour absolute limit ends the session through a 401 on the next call or the focus revalidation, so the Security desk may see the expiry toast at shift change.
6. `/verify-email` and `/reset-password` accept a `token` query parameter. APP does not log or persist it. AUTH removes it from the URL (`history.replaceState`) after reading it.

**Performance budget (assumption, confirm at kickoff):** initial JS 250 KB gzip or less (login route), each feature chunk 150 KB gzip or less.

**Edge cases:** deep link to `/appointments/:id` while logged out returns to that page after login. Two tabs: logging out in one tab, the other tab gets a 401 on its next call or on focus and redirects. Browser back after logout must not show cached private pages (all `/api` calls are `no-store`; the cache is cleared on logout).

## 9. Security, privacy and audit

- Roles: enforced here only for UX. Server RBAC is authoritative.
- `sanitizeNext` prevents open redirects. No tokens, names or phone numbers appear in routes or query strings (except the single-use `token` for verify and reset, removed after read).
- `ErrorBoundary` and the global error handlers log no request or response bodies.
- No third-party scripts, fonts or CDNs. Build output is CSP compatible (no inline scripts, no `eval`).
- No audit rows are written by the frontend.

## 10. Testing requirements

Vitest + React Testing Library with the fake EventSource and MSW from TEST:

1. Guard matrix: loading, unauthenticated, TA on `/gate` (Forbidden), Security on `/appointments` (Forbidden), authenticated user on `/login` (redirect home), `must_change_password` on `/appointments` (redirect to `/change-password`).
2. `sanitizeNext` table test: accepts `/appointments/123?x=1`; rejects `//evil.com`, `https://evil.com`, `/\evil.com`, `javascript:alert(1)`, empty, `/login`.
3. `homePathFor` for both roles.
4. Route table test: every route in the table renders its placeholder for an allowed role.
5. Session expiry: 401 triggers one toast, cache cleared, redirect with `next`. 401 from `/auth/me` at boot does not toast.
6. `PASSWORD_CHANGE_REQUIRED` rejection redirects.
7. `SecurityLayout` mounts exactly one stream for Security and none for TA.
8. `AppShell` shows the right nav items for each role. Mobile sheet opens and closes with the keyboard.
9. `ErrorBoundary` fallback appears and resets on navigation.
10. Playwright (owned by TEST): login as each role lands on the right home. Mobile viewport shows the sheet nav.
11. Accessibility: `axe` on shell, 404 and 403 pages.

## 11. Definition of Done

- [ ] Global DoD in `FE/SPEC.md` Section 6.
- [ ] `npm run lint`, `format:check`, `typecheck`, `test`, `build`, `api:types:check` all pass in CI.
- [ ] Route table in section 8 matches `FE/SPEC.md` Section 5 and `ROUTES` constants are used everywhere (no hard-coded paths in features).
- [ ] `docker build --target web-build` works in the pipeline and the Nginx image consumes the output.
- [ ] No inline scripts in `dist/index.html`. No source maps in the deployed artefact.
- [ ] Section 12 items either resolved or agreed with deploy and backend teams.

## 12. Open items and assumptions

1. **CSP and inline styles (deploy).** Tech plan 8.5 says CSP "self only, no inline scripts". Radix and some shadcn primitives set inline `style` attributes (positioning, CSS variables). Confirm that `style-src` allows `'unsafe-inline'` for styles (scripts stay strict). Otherwise component positioning breaks. Needs an answer from the deploy team before FE-APP-01 completes.
2. **PASSWORD_CHANGE_REQUIRED handling.** The interfaces file lists only `onUnauthenticated`. APP handles `PASSWORD_CHANGE_REQUIRED` in the global QueryCache and MutationCache error handlers instead of adding a second callback to API.
3. **OpenAPI input.** The BE spec set has no `export-openapi` CLI command. APP assumes either a running dev backend (`/openapi.json`, enabled in dev only per tech plan 5.4) or a committed `BE/openapi.json` exported by a CI job. Agree with the BE team.
4. **Generated types are committed.** Chosen so FE can work without a backend. The drift check in CI keeps them honest.
5. **`/alerts` for TA** is a read-only page under `AppShell` (no Security layout). The route list in `FE/SPEC.md` Section 5 gives it to ALERT. TA does not open the SSE stream.
6. **Performance budget numbers** (250 KB and 150 KB gzip) are assumptions.
7. **TA approvals nav badge** is optional and not required for v1.
8. **Security alerts route** is `/gate/alerts` (per FE/SPEC.md Section 5), shown as "Alerts" in the Security nav.
9. Interfaces gap: `FE/MODULE-INTERFACES.md` Section 5 does not list `homePathFor`, `sanitizeNext` or `ROUTES`. They are added here as APP exports used by AUTH and the features.
