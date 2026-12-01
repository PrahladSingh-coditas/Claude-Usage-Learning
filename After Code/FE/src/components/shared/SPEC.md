# Shared application components (FE/src/components/shared/)

| Item | Detail |
|---|---|
| Module ID | SHARED |
| Path | `FE/src/components/shared/` |
| Layer | Frontend |
| Roadmap phase | 0 to 3 (basic states in phase 0 and 1, status and variance pieces by phase 3) |
| Suggested skills | React, Tailwind, accessibility, TypeScript, React Testing Library |
| Status | Not started |

## 1. Purpose

SHARED contains the app-specific components that more than one feature needs: status badges, variance labels, the masked Aadhaar display, IST date and time display, confirm and reason dialogs, standard page states (loading, empty, error) and the person summary card.

They give the application one consistent vocabulary. For example, "Inside" and "Overdue" look the same on the gate list, the inside list, the TA detail page and the daily log. They contain **no data fetching** and **no business rules**: they display what the API returned. In particular they never compute a status, a delay or an alert state.

## 2. Traceability

| Reference | How |
|---|---|
| BR-10, BR-26 | `VarianceLabel` shows On time, Late by X min, Early by X min as returned by the API (`Variance`) |
| BR-24 | Read-only status display for TA uses the same `StatusBadge` and `VarianceLabel` |
| BR-08, NFR Privacy | `MaskedAadhaar` only shows `XXXX-XXXX-1234`. Never a full number |
| BR-21, BR-28, BR-14 | `ReasonDialog` for cancellation, time correction and remarks, with the "do not enter personal details" hint (tech plan 9.2) |
| BR-35 | Dialogs give the user a clear confirmation step for state-changing actions |
| NFR Usability | Big badges, 44 px targets, simple states for a busy gate desk |
| Tech plan 11.2 | Large status badges (`Scheduled`, `Inside`, `Overdue`, `Completed`), single `formatIST()` helper |
| Tech plan 11.2 Accessibility | Text and icon with colour, Radix primitives, `axe` checks |

## 3. Dependencies

- **Needs:** UI (Button, Dialog, AlertDialog, Textarea, Badge, Skeleton), STYLE (status tokens), TIME (`formatIST`, `formatVariance`), API (`ApiError`, types `Appointment`, `AppointmentStatus`, `AlertState`, `Variance`).
- **Used by:** APPT, GATE, ALERT, ADMIN, REPORT, AUTH, APP.

## 4. Folder contents

```
FE/src/components/shared/
  status-config.ts          # single mapping: status to label, icon, token classes, aria text
  StatusBadge.tsx
  AlertStateBadge.tsx
  VarianceLabel.tsx
  MaskedAadhaar.tsx
  ISTDateTime.tsx
  ConfirmDialog.tsx
  ReasonDialog.tsx
  PageHeader.tsx
  LoadingState.tsx
  EmptyState.tsx
  ErrorState.tsx
  error-messages.ts         # getErrorMessage(ApiError) and the code to message table
  PersonCard.tsx
  index.ts                  # public exports
  __tests__/                # one test file per component
```

## 5. Scope

**In scope:** the components listed in `FE/MODULE-INTERFACES.md` Section 4 with exactly those names and props, plus `status-config.ts` and `error-messages.ts` as their internals.

**Out of scope**

- `ConnectionIndicator`, `AlertBanner`, `AlertSoundToggle` (ALERT module).
- Feature-specific tables, filters and forms (each feature).
- Data fetching and mutations (features).
- Computing anything about time or status (TIME and the server).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| FE-SHARED-01 | `status-config.ts`, StatusBadge and AlertStateBadge | One typed record per `AppointmentStatus` and per `AlertState` with `label`, `icon` (lucide), `className` from STYLE tokens, `description` for screen readers. Appointment map: `scheduled` = "Scheduled" (Clock icon), `checked_in` = "Inside" (UserCheck), `pending_checkout` = "Overdue" (AlertTriangle), `completed` = "Completed" (CheckCircle2), `cancelled` = "Cancelled" (XCircle). `StatusBadge` props `{ status: AppointmentStatus; overdue?: boolean; size?: 'md' \| 'lg' }`: shows "Overdue" when `status === 'pending_checkout'` **or** `overdue === true` (callers pass `overdue={appointment.open_alert != null}`, never a value computed from times). `lg` = at least 44 px high with 18 px text for the gate list. Icon `aria-hidden`, text always visible, no tooltip dependency. Alert state map: `open` "Open", `acknowledged` "Acknowledged", `cleared` "Cleared", `unresolved` "Unresolved" (red solid badge, per tech plan 7.6). TypeScript exhaustiveness check so a new enum value breaks the build | All five statuses render the right label, icon and colour. `overdue` with `checked_in` shows "Overdue". Contrast checked by STYLE script. `axe` clean. A unit test asserts every enum value has an entry | UI, FE-STYLE-03 | M |
| FE-SHARED-02 | VarianceLabel | Props `{ variance: Variance \| null; context: 'arrival' \| 'departure' }`. Renders `formatVariance(variance, context)` with a variant colour (`late` amber, `early` blue, `on_time` green) plus an icon (ArrowUp for late, ArrowDown for early, Check for on time). `null` renders "Not recorded" in muted text with a dash icon (for arrival: no check-in yet; for departure: not checked out). Wrapper is a `<span>` with an accessible name such as "Arrival: Late by 12 min" through visually hidden text. Does not compare times itself | `{kind:'late', minutes:12}` shows "Late by 12 min". `{kind:'on_time', minutes:0}` shows "On time". `{kind:'early', minutes:5}` shows "Early by 5 min". `null` shows the muted placeholder. Screen reader text includes the context word | FE-SHARED-01, TIME | S |
| FE-SHARED-03 | MaskedAadhaar | Props `{ value: string }`. The API value must match `/^XXXX-XXXX-\d{4}$/`. If it matches, render it in the monospace stack with `aria-label="Aadhaar number ending <last 4 digits>"` (the full masked string is not read out character by character). If it does **not** match (for example the backend regressed and sent something longer), **render the fixed placeholder `XXXX-XXXX-••••` and never display the raw value**; in dev mode also `console.error('MaskedAadhaar received an unmasked value')` without printing the value. No copy button | Valid value renders unchanged. A 12-digit value `123456789012` renders the placeholder and not a single digit of the input. Empty string renders the placeholder | STYLE | S |
| FE-SHARED-04 | ISTDateTime | Props `{ value: string \| null \| undefined; style?: 'date' \| 'time' \| 'datetime' \| 'datetime-long' \| 'relative' }`, default `'datetime'`. Renders `<time dateTime={value}>` with `formatIST(value, style)`. Null or undefined renders an em dash with "Not available" screen reader text. `title` attribute shows the long form for the `relative` style. Uses `tabular-nums`. Never calls `Date` formatting directly | `2026-12-01T05:00:00Z` with `datetime` renders `01 Dec 2026, 10:30`. Null renders `—`. Browser time zone set to `America/New_York` gives the same output | TIME | S |
| FE-SHARED-05 | ConfirmDialog | Props `{ title; description; confirmLabel; destructive?; onConfirm; open; onOpenChange }` built on `AlertDialog`. `onConfirm` may return a promise: the confirm button shows `loading` and the dialog stays open until it resolves; on rejection the dialog stays open (the caller shows the error). Destructive style on the confirm button when `destructive`. Default focus on Cancel. Esc and overlay click cancel unless pending | Confirm calls `onConfirm` once even if clicked twice. Pending state disables both buttons. Esc cancels when not pending. Focus returns to the trigger | UI | S |
| FE-SHARED-06 | ReasonDialog | Props `{ title; label; required; maxLength; onSubmit(reason: string); open; onOpenChange; pending; error }`. Built on `Dialog` with a `Textarea` (autofocus), a character counter ("120 / 500"), and the hint "Do not enter personal details" (tech plan 9.2). Trims the input. If `required`, submit is disabled while the trimmed text is empty. `maxLength` enforced in the input and in validation. `pending` shows loading on submit and disables the form. `error` is an `ApiError` or `null`: shows its message and, if `error.fields.reason` exists, the field message under the textarea. Text is cleared when the dialog closes or after a successful submit (caller closes). Submits on Ctrl+Enter or Cmd+Enter. Used for cancel (1 to 500), time correction (reason), remarks (1 to 1000) | Empty or whitespace-only input cannot be submitted when `required`. Reason is trimmed before `onSubmit`. Counter updates. Hint is visible. Server field error is shown. Double submit is blocked by `pending`. Esc does not close while pending | UI. Uses `getErrorMessage` from FE-SHARED-09 (stub it until that task lands) | M |
| FE-SHARED-07 | PageHeader | Props `{ title: string; description?: ReactNode; actions?: ReactNode; backTo?: { to: string; label: string } }`. Renders one `<h1>` (focus target after route change via `tabIndex={-1}` and an effect that focuses it), optional description, and an actions slot that wraps below the title on narrow screens. Sets `document.title` to `<title> · <app name>` | One `h1` per page. Focus moves to the heading on route change. At 360 px actions wrap without overflow | UI | S |
| FE-SHARED-08 | LoadingState and EmptyState | `LoadingState`: `{ label?: string; variant?: 'spinner' \| 'list' \| 'detail' }` with `role="status"` and `aria-live="polite"`, skeleton rows for list and detail variants, text "Loading…". `EmptyState`: `{ title; description?; action?: ReactNode; icon?: ReactNode }` for "No appointments today" style messages, never an error look | Loading is announced once. Skeletons are `aria-hidden`. Empty state shows the optional action button | UI | S |
| FE-SHARED-09 | ErrorState and `error-messages.ts` | `getErrorMessage(error: unknown): { title: string; message: string; requestId?: string }` maps `ApiError.code` to plain-language text. Table: `UNAUTHENTICATED` "Your session has ended. Please sign in again."; `FORBIDDEN` "You do not have permission to do this."; `NOT_FOUND` "We could not find this item. It may have been removed."; `INVALID_STATE` "This action is no longer possible because the appointment changed. The page has been refreshed."; `CHECKIN_WRONG_DATE` "Check-in is only allowed on the appointment date."; `ALREADY_CHECKED_IN` "This interviewee is already checked in."; `ALREADY_CHECKED_OUT` "This visit is already completed."; `CONFLICT` "This was changed by someone else. Reload and try again."; `ACCOUNT_LOCKED` "Too many failed attempts. Try again later."; `RATE_LIMITED` "Too many requests. Please wait a moment."; `EXPORT_RANGE_TOO_LARGE` "Choose a shorter date range."; `DURATION_NOT_INCREASED` "The new duration must be longer than the current one."; `NETWORK_ERROR` "Cannot reach the server. Check the network and retry."; `TIMEOUT`, `SERVER_UNAVAILABLE`, `INTERNAL_ERROR` "Something went wrong on our side."; unknown codes use the server `message`. `VALIDATION_ERROR` returns "Please correct the highlighted fields." Every other contract code has an entry (test enforces). `ErrorState` props `{ error: ApiError; onRetry?: () => void }` renders `role="alert"`, title, message, "Reference: <requestId>" when present (selectable text), and a Retry button when `onRetry` is given | Each contract error code returns a non-empty message. Unknown code falls back to the server message. Request ID is shown. `onRetry` is called on click. `axe` clean | UI, API (`ApiError`) | M |
| FE-SHARED-10 | PersonCard | Props `{ appointment: Appointment }`. Two blocks: **Interviewee** (full name as heading, position, phone as `tel:` link, email as `mailto:` link, `MaskedAadhaar`) and **Interviewer** (name, employee ID, department if present). Definition list (`dl`) markup. Large type for the name (gate use). Never shows more than what the API returned. Text wraps (long emails) and does not overflow at 360 px. Used on the gate check-in dialog and the TA detail page | Renders every field from a fixture. Missing optional interviewer fields are omitted, not shown as "null". Aadhaar goes through `MaskedAadhaar`. Long email wraps. `axe` clean | FE-SHARED-03 | S |
| FE-SHARED-11 | Public surface, docs and tests | `index.ts` exports every component and `getErrorMessage`. Add a short usage section to this folder's README comment block at the top of `index.ts`. Write the test files listed in section 10. Add an ESLint rule (or review checklist item) that features must not render raw `appointment.status` strings or `toLocaleString` and must use `StatusBadge` and `ISTDateTime` | `import { StatusBadge } from '@/components/shared'` works. All tests in section 10 pass | FE-SHARED-01 to 10 | S |

## 7. Interfaces

Exactly as in `FE/MODULE-INTERFACES.md` Section 4:

| Component | Props |
|---|---|
| `StatusBadge` | `{ status: AppointmentStatus; overdue?: boolean; size?: 'md' \| 'lg' }` |
| `AlertStateBadge` | `{ state: AlertState }` |
| `VarianceLabel` | `{ variance: Variance \| null; context: 'arrival' \| 'departure' }` |
| `MaskedAadhaar` | `{ value: string }` |
| `ISTDateTime` | `{ value: string; style?: ... }` (this spec also accepts `null` and `undefined` for convenience) |
| `ConfirmDialog` | `{ title; description; confirmLabel; destructive?; onConfirm; open; onOpenChange }` |
| `ReasonDialog` | `{ title; label; required; maxLength; onSubmit(reason); open; onOpenChange; pending; error }` |
| `PageHeader`, `LoadingState`, `EmptyState`, `ErrorState({ error: ApiError; onRetry })` | Standard states |
| `PersonCard` | `{ appointment }` |

Additional export: `getErrorMessage(error)` for features that show errors inline or in toasts.

## 8. Rules, validation and edge cases

1. **No client-side status logic.** Labels come from the API enum. The `overdue` flag is passed by the caller from `open_alert`, never from a time comparison.
2. **Colour is never the only signal.** Every badge and variance label has visible text and an icon.
3. **Masking is a safety net.** The backend is the control. `MaskedAadhaar` additionally refuses to print anything that is not already masked.
4. **Reasons** are free text and may contain personal data. The hint is always visible in `ReasonDialog`. Reason text is never written to the console or to toasts.
5. **Pending actions** always disable the submit control so a double click cannot create a double check-in or a double cancel.
6. **Error text**: plain language, say what to do next, show a request reference for support, never show stack traces or raw JSON.
7. **Dates and times** are displayed through `ISTDateTime` or `formatIST` only.
8. **Overflow**: all components must work at 360 px, with long names and emails wrapping.
9. **Screen readers**: loading and error states announce themselves (`role="status"`, `role="alert"`). Do not announce on every re-render.

## 9. Security, privacy and audit

- No network calls and no audit writes.
- `MaskedAadhaar` never shows unmasked digits. `PersonCard` shows PII on screen only as supplied by the API and does not copy it to the console, title, URL or `localStorage`.
- `ErrorState` shows the request ID so support can find the log line. It does not show request bodies.
- Callers must not pass PII into toast text or `ConfirmDialog` descriptions beyond what the screen already shows.

## 10. Testing requirements

Vitest + React Testing Library + `vitest-axe`:

1. `StatusBadge`: each status renders label and icon. `checked_in` with `overdue` renders "Overdue". `size="lg"` height at least 44 px class. Enum exhaustiveness test.
2. `AlertStateBadge`: four states, `unresolved` uses the solid style.
3. `VarianceLabel`: late, early, on_time, null, both contexts, accessible name.
4. `MaskedAadhaar`: valid, 12 digits, 4 digits only, empty, lowercase `xxxx`. Raw input never appears in the DOM (`container.textContent` assertion).
5. `ISTDateTime`: formats with `TZ=UTC` and `TZ=America/New_York`; null renders dash; the `dateTime` attribute holds the original value.
6. `ConfirmDialog`: confirm once, pending state, Esc, focus return, destructive style.
7. `ReasonDialog`: required validation, trim, max length, counter, hint visible, server field error, pending, Ctrl+Enter, clears on close.
8. `getErrorMessage`: every contract error code (list from `BE/API-CONTRACT.md` Section 1.2) returns text. Unknown code falls back. Request ID extracted.
9. `ErrorState`: retry callback, `role="alert"`, request ID shown.
10. `PersonCard`: full and minimal fixtures, links, wrapping, Aadhaar masked.
11. `PageHeader`: single `h1`, focus on mount, `document.title`.
12. `axe` on every component in default and error states.

## 11. Definition of Done

- [ ] Global DoD in `FE/SPEC.md` Section 6.
- [ ] Every component in `FE/MODULE-INTERFACES.md` Section 4 exists with the listed props and an `index.ts` export.
- [ ] Every enum value (status, alert state, variance kind, error code) has a visible label, a test and a contrast-checked colour.
- [ ] No component contains `fetch`, `useQuery` or status calculations.
- [ ] Used by at least one screen of each of APPT and GATE before phase 3 sign-off (proves the shared API is right).

## 12. Open items and assumptions

1. **`StatusBadge` `overdue` prop semantics.** The interfaces file defines the prop but not its source. Assumed: callers pass `open_alert != null`. Confirm with the ALERT and GATE specs that they use the same rule. When the status is `pending_checkout` the label is "Overdue" regardless.
2. **Label "Inside"** for `checked_in` follows the tech plan 11.2 badge names. The BRD calls the state "Checked-in". The gate screens use "Inside". TA screens may want "Checked in". Confirm with TA. Default: "Inside" everywhere for consistency.
3. **Error message wording** is a proposal. Review with TA and Security leads.
4. **`ISTDateTime` null handling** extends the interface (`value: string`) to accept null and undefined. Harmless widening.
5. **Phone display** in `PersonCard` uses a `tel:` link so a phone user can tap to call. Confirm this is wanted at the gate.
6. **Extra export** `getErrorMessage` is not in `FE/MODULE-INTERFACES.md`. Please add it.
