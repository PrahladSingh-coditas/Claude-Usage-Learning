# Frontend (FE/): Root Spec

| Item | Detail |
|---|---|
| Layer | Frontend |
| Stack | React 19 (or 18 LTS), Vite, TypeScript (strict), Tailwind CSS + shadcn/ui (Radix), TanStack Query, React Hook Form + Zod, React Router, `date-fns` + `date-fns-tz` |
| Contract | [../BE/API-CONTRACT.md](../BE/API-CONTRACT.md) |
| Sources | [../BRD.md](../BRD.md), [../techStackImplementation.md](../techStackImplementation.md) (Section 11), [../SPEC_TEMPLATE.md](../SPEC_TEMPLATE.md) |

## 1. Purpose

A responsive single-page app for two internal roles: **TA** (desktop-first, schedules interviews, manages accounts) and **Security** (mobile-first gate desk: check-in, check-out, alerts). Interviewees never use it (BR-15).

The frontend is a **thin client**. It renders server state, collects input and calls the API. Server validation is authoritative and the server RBAC is the real access control. Route guards are only for usability. The frontend never computes expected departure, delay, variance, alert status or check-in eligibility. It only displays what the API returns.

## 2. Module index

Task IDs are `FE-<MODULE>-NN`.

| Module ID | Folder | Phase | What it owns |
|---|---|---|---|
| APP | [src/app/](src/app/SPEC.md) | 0 | Project scaffold, providers, router, role guards, app shell, error boundary |
| STYLE | [src/styles/](src/styles/SPEC.md) | 0 | Tailwind config, design tokens, print stylesheet |
| UI | [src/components/ui/](src/components/ui/SPEC.md) | 0 | shadcn/ui primitives, customised for 44 px touch targets |
| SHARED | [src/components/shared/](src/components/shared/SPEC.md) | 0 to 3 | App-specific reusable components (status badge, masked Aadhaar, IST date, variance label, confirm dialog, empty and error states) |
| API | [src/lib/api/](src/lib/api/SPEC.md) | 0 | Typed fetch client, CSRF, error mapping, generated types, query-key factory |
| TIME | [src/lib/time/](src/lib/time/SPEC.md) | 0 | `formatIST()` and all date helpers |
| SCHEMA | [src/lib/schemas/](src/lib/schemas/SPEC.md) | 1 to 2 | Zod schemas and form validation helpers |
| SSE | [src/lib/sse/](src/lib/sse/SPEC.md) | 4 | `useAlertStream`, polling fallback, connection state |
| AUTH | [src/features/auth/](src/features/auth/SPEC.md) | 1 | Login, signup, verify email, forgot and reset password, change password, session hook |
| ADMIN | [src/features/admin/](src/features/admin/SPEC.md) | 1 and 2 | Security users, TA approvals, settings |
| APPT | [src/features/appointments/](src/features/appointments/SPEC.md) | 2 | TA list, calendar, create and edit form, detail, reschedule, cancel, extend duration |
| GATE | [src/features/gate/](src/features/gate/SPEC.md) | 3 | Security today list, check-in and check-out dialog, inside list, time correction |
| ALERT | [src/features/alerts/](src/features/alerts/SPEC.md) | 4 | Alert banner, alerts screen, acknowledge, remarks, sound toggle |
| REPORT | [src/features/reports/](src/features/reports/SPEC.md) | 5 | Daily log (view, print, PDF), export |
| TEST | [tests/](tests/SPEC.md) | 0 to 6 | Vitest setup, Playwright E2E, axe, mock API (MSW) |

## 3. Dependency graph and build order

```
APP + STYLE + UI + API + TIME  (Phase 0, build first, in parallel)
        │
        ├─► SHARED ─► AUTH ─► ADMIN
        │                │
        │                └─► APPT ─► GATE ─► ALERT (needs SSE)
        │                              │
        └─► SCHEMA                      └─► REPORT
```

| Phase | Modules | Exit criteria |
|---|---|---|
| 0 Foundations | APP, STYLE, UI, API, TIME, TEST (scaffold) | Empty app served by the Nginx image. Generated API types build in CI |
| 1 Auth and users | AUTH, ADMIN (security users, approvals), SHARED (basics), SCHEMA (auth) | All auth flows work against the real API and pass E2E |
| 2 Appointments | APPT, ADMIN (settings), SCHEMA (appointment) | TA journey demo-able, forms validate |
| 3 Security gate | GATE, SHARED (status and variance parts) | Gate flow demo-able on phone and PC |
| 4 Alerts | SSE, ALERT | Alert shows in-app within 5 s of the server event. Fallback polling proven |
| 5 Reports | REPORT | Print and export checked on real printers and Excel |
| 6 Hardening | all | Accessibility pass, E2E on Chromium and a mobile viewport, UAT |

Frontend can start every phase against a **mock API** (MSW handlers generated from the contract, owned by TEST) before the backend module ships.

## 4. Conventions (apply to every module)

| Topic | Rule |
|---|---|
| Structure | Feature folders: `components/`, `hooks/`, `api.ts` (query and mutation hooks), `pages/`, `schemas.ts` when feature specific, `index.ts` exporting only the public surface. Features do not import from each other's internals. Shared code goes to `components/shared` or `lib/` |
| Server state | TanStack Query only. Query keys come from the factory in `lib/api`. No global store library |
| Forms | React Hook Form + Zod. Show server `fields` errors on the matching inputs |
| Dates | Only through `lib/time` (`formatIST`, `toISTInput`, `fromISTInput`, `istDayRange`). Never `toLocaleString`, never `new Date().toString()` in components |
| Errors | The API client throws `ApiError { code, message, fields, status }`. Screens map codes to messages. Unknown codes show the server message and a request ID |
| Mutations | Disable the submit button while pending (prevents double check-in). Invalidate the right query keys on success |
| Auth | The CSRF token is held in memory (from `/auth/me`). Never in localStorage. On a `401 UNAUTHENTICATED`, redirect to `/login` and keep the return path |
| Roles | `RequireRole` guard on routes. Hide controls the role cannot use. Never rely on hiding for security |
| PII | Aadhaar only as returned (`aadhaar_masked`). Never log API bodies to the console. No PII in URLs, query strings, analytics or error reports. Free-text reason fields show the hint "Do not enter personal details" |
| Accessibility | WCAG 2.1 AA. Keyboard operable, visible focus, labels on every input, colour is never the only signal (status badges carry text and icon) |
| Responsive | Mobile-first. Tested at 360, 768 and 1280 px. Touch targets 44 px or larger on `/gate/*` |
| i18n | English only in this release. User-facing strings in one place per feature (`messages.ts`) so that a later translation is possible |
| Security | No `dangerouslySetInnerHTML`. CSP-compatible (no inline scripts, no `eval`). No third-party scripts or CDNs |
| Typing | `strict`, no `any`, API types come only from the generated file |
| Style | ESLint, Prettier. `tsc --noEmit` in CI |

## 5. Routes (owned by APP, implemented by features)

| Route | Role | Module |
|---|---|---|
| `/login`, `/signup`, `/verify-email`, `/forgot-password`, `/reset-password` | public | AUTH |
| `/change-password` | any, forced when `must_change_password` | AUTH |
| `/appointments`, `/appointments/new`, `/appointments/:id`, `/appointments/:id/edit` | TA | APPT |
| `/admin/security-users`, `/admin/ta-approvals`, `/admin/settings` | TA | ADMIN |
| `/gate`, `/gate/inside`, `/gate/alerts` | SEC | GATE, ALERT |
| `/alerts` (read-only list) | TA | ALERT |
| `/reports/daily-log`, `/reports/export` | TA, SEC | REPORT |
| `/` | any | redirect: TA to `/appointments`, SEC to `/gate` |
| `*` | any | Not found page |

## 6. Global Definition of Done (applies to every task)

- [ ] Matches the API contract. Types come from the generated OpenAPI file. No hand-written API types.
- [ ] Works at 360, 768 and 1280 px. Gate screens are usable one-handed on a phone.
- [ ] Loading, empty, error and permission-denied states are all implemented.
- [ ] Keyboard and screen-reader pass done. `axe` reports no serious or critical issue on the screen.
- [ ] All times shown in IST through `lib/time`.
- [ ] No PII in logs or URLs.
- [ ] Component and hook tests (Vitest + React Testing Library) for logic and states. Playwright cases added for the module's main journey.
- [ ] `eslint`, `prettier --check`, `tsc --noEmit`, `vitest` green in CI.
- [ ] The module's `SPEC.md` task rows are updated and any deviation is written into section 12 of that spec.
- [ ] One reviewer approved and the pipeline is green.

## 7. How to pick up a task

1. Read the module's `SPEC.md`, the API contract section it uses, and the BRD requirements it lists.
2. If the backend module is not ready, develop against the MSW mock handlers (TEST module).
3. Branch name `fe/<TASK-ID>-short-name`. Merge request title starts with the task ID. Attach screenshots at 360 and 1280 px.
4. Tick the acceptance criteria in the merge request description.

## 8. UX principles (from the BRD usability requirement)

1. **Gate desk first**: check-in and check-out in two taps from the list. Search box focused on load. Big status badges.
2. **Never hide an alert**: the alert banner is persistent and cannot be dismissed while an alert is open.
3. **Show connection health**: a "Live / Reconnecting" indicator on the Security screens, so staff know when real-time delivery is down.
4. **Read-only means read-only**: TA sees visit status but gets no controls to change it. Locked fields are shown disabled with the reason.
5. **Calm errors**: plain-language messages, an explanation of what to do next, no raw codes except the request ID.
