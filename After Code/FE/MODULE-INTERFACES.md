# Frontend: Cross-Module Interfaces

The shared names and seams between frontend modules. Teams code against these so features can be built in parallel. Changing a signature here needs agreement from the owner and every consumer. The HTTP seams are in [../BE/API-CONTRACT.md](../BE/API-CONTRACT.md).

## 1. `lib/api` (module API)

| Name | Meaning |
|---|---|
| `api.get<T>(path, { params, signal })`, `api.post<T>(path, body?)`, `api.patch`, `api.put`, `api.delete` | Typed fetch wrapper. Base `/api/v1`, `credentials: "same-origin"`, JSON, sets `X-CSRF-Token` on unsafe methods |
| `setCsrfToken(token)`, `clearSession()` | Called by AUTH after `/auth/me` and login |
| `ApiError` | `{ status, code, message, fields?, details?, requestId }`. Network failures become `ApiError` with `code = "NETWORK_ERROR"` |
| `onUnauthenticated(handler)` | APP registers a handler (redirect to `/login?next=`) |
| `downloadFile(path, params, fallbackName)` | Fetches a file response and triggers a browser download. Used by REPORT |
| `queryKeys` | Factory: `me`, `settings`, `appointments.list(params)`, `appointments.calendar(from, to)`, `appointments.detail(id)`, `appointments.audit(id)`, `gate.today(q, status)`, `gate.appointment(id)`, `gate.inside`, `gate.corrections(id)`, `alerts.list(params)`, `alerts.active`, `alerts.detail(id)`, `users.security(status)`, `users.taApprovals(status)`, `reports.dailyLog(date)` |
| `types.ts` | Named re-exports from the generated `generated/schema.d.ts`: `User`, `Role`, `Appointment`, `AppointmentDetail`, `AppointmentInput`, `AppointmentStatus`, `Variance`, `VisitSummary`, `Alert`, `AlertSummary`, `AlertState`, `AuditEntry`, `Correction`, `ScheduleHistory`, `DailyLogRow`, `Settings`, `Page<T>` |

## 2. `lib/time` (module TIME)

| Function | Meaning |
|---|---|
| `formatIST(value, style)` | `style` is `"date"` (`01 Dec 2026`), `"time"` (`10:30`), `"datetime"` (`01 Dec 2026, 10:30`), `"datetime-long"` (adds weekday and seconds), `"relative"` (`12 min ago`) |
| `istToday()` | Today's date string `YYYY-MM-DD` in IST |
| `istDayRange(date)` | `{ from: ISO, to: ISO }` |
| `toISTInput(iso)` | `{ date: "YYYY-MM-DD", time: "HH:mm" }` for form fields |
| `fromISTInput({ date, time })` | ISO string with `+05:30` for requests |
| `minutesBetween(a, b)` | Whole minutes |
| `formatDuration(min)` | `1 h 30 min` |
| `formatVariance(v, context)` | `context` is `"arrival"` or `"departure"`. Returns `On time`, `Late by 12 min` or `Early by 5 min`. For `departure` the wording is the same (BR-26: on time, late or early compared with expected departure) |
| `useNow(intervalMs)` | Hook returning a ticking `Date`, used for "minutes inside" display between refetches |
| `useServerClock(serverTime)` | Offset-corrected clock so a wrong PC clock cannot mislead the gate desk |

## 3. `lib/schemas` (module SCHEMA)

All form schemas live here: `loginSchema`, `signupSchema`, `passwordSchema`, `changePasswordSchema`, `resetPasswordSchema`, `securityUserSchema`, `appointmentInputSchema` (with IST date and time parts, converted by `toAppointmentRequest(values)`), `rescheduleSchema`, `cancelSchema`, `extendDurationSchema`, `correctionSchema`, `remarksSchema`, `settingsSchema`, `exportRangeSchema`. Helper: `applyServerFieldErrors(form, apiError)`. Exported types are `z.infer` of each schema.

## 4. `components/ui` and `components/shared`

`components/ui` are shadcn primitives (Button, Input, Select, Dialog, Sheet, Tabs, Table, Badge, Toast, Tooltip, Calendar, DatePicker, Form, Skeleton, Switch, Checkbox, Textarea, DropdownMenu, AlertDialog, Popover).

`components/shared` (app-specific):

| Component | Props |
|---|---|
| `StatusBadge` | `{ status: AppointmentStatus; overdue?: boolean; size?: "md" \| "lg" }`. Text plus icon plus colour. Labels: Scheduled, Inside, Overdue, Completed, Cancelled |
| `AlertStateBadge` | `{ state: AlertState }` |
| `VarianceLabel` | `{ variance: Variance \| null; context: "arrival" \| "departure" }` |
| `MaskedAadhaar` | `{ value: string }` (already masked by the API) |
| `ISTDateTime` | `{ value: string; style?: ... }` wraps `formatIST` in `<time dateTime>` |
| `ConfirmDialog` | `{ title; description; confirmLabel; destructive?; onConfirm; open; onOpenChange }` |
| `ReasonDialog` | `{ title; label; required; maxLength; onSubmit(reason); open; onOpenChange; pending; error }`. Shows the "Do not enter personal details" hint |
| `PageHeader`, `LoadingState`, `EmptyState`, `ErrorState({ error: ApiError; onRetry })` | Standard states. `ErrorState` shows the request ID when present |
| `PersonCard` | `{ appointment }`: interviewee and interviewer summary block used on the gate and detail screens |
| `DataTable`-style list pieces | per feature, not shared |

## 4a. Feature public surfaces

| Feature | Exports used by others |
|---|---|
| `features/auth` | `useSession()` returns `{ user, role, csrfToken, isLoading, isAuthenticated }`. `LoginPage` and the other pages for the router. `useLogout()` |
| `features/alerts` | `AlertBanner`, `ConnectionIndicator`, `useActiveAlerts()`, `AlertSoundToggle` (used by the AppShell on Security routes) |
| `lib/sse` | `useAlertStream()` returns `{ status: "live" \| "reconnecting" \| "polling" }` and invalidates the relevant query keys. Mounted once by `SecurityLayout` in APP |
| `features/gate` | `GatePages` for the router, `useTodayAppointments()` |
| `features/appointments` | `AppointmentPages` for the router |
| `features/admin` | `AdminPages` for the router |
| `features/reports` | `ReportPages` for the router |

## 5. `app` (module APP)

`AppProviders` (QueryClient, Router, Toaster, session bootstrap), `routes.tsx`, `RequireAuth`, `RequireRole({ roles })`, `PublicOnly`, `AppShell` (header, role nav, user menu, outlet), `SecurityLayout` (mounts `useAlertStream`, `AlertBanner`, `ConnectionIndicator`), `ErrorBoundary`, `NotFoundPage`, `ForbiddenPage`.
