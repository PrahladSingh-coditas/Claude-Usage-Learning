# Appointments feature (FE/src/features/appointments/)

| Item | Detail |
|---|---|
| Module ID | APPT |
| Path | FE/src/features/appointments/ |
| Layer | Frontend |
| Roadmap phase | 2 |
| Suggested skills | React, React Hook Form + Zod, TanStack Query (infinite queries), date and time zone handling, accessible forms and dialogs, responsive calendar layouts |
| Status | Not started |

## 1. Purpose

The TA workspace for interview appointments: find them (list and calendar), create and edit them, reschedule, cancel, extend the duration after check-in, and see the read-only visit status that Security records (arrival, departure, delay, alerts, corrections) together with the history and audit trail.

All TA users see and manage all appointments (BR-23). The screens do not calculate any business value. Expected departure, status, variances and the state rules come from the server. The form only shows a clearly labelled preview of the expected departure (decision D1 in section 12).

## 2. Traceability

| BR | Where it shows up |
|---|---|
| BR-02 | Create form and page |
| BR-03 | Interviewer section: name and employee ID mandatory, department, email, phone optional |
| BR-04 | Interviewee section: full name, phone, email, position, Aadhaar last 4 |
| BR-05 | Schedule section: interview date and time, expected arrival date and time |
| BR-06 | Duration input. Expected departure read-only (preview before save, server value after) |
| BR-19 | Edit page, only while `scheduled` |
| BR-20 | Reschedule dialog and schedule history list |
| BR-21 | Cancel dialog with mandatory reason, only while `scheduled`. Cancelled rows stay visible in the list and detail |
| BR-22 | After check-in all fields locked. Only "Extend duration" is offered |
| BR-23 | No owner filter. List shows all appointments |
| BR-24 | Read-only visit status in list and detail (check-in status, actual arrival, actual departure, delay) |
| BR-35 | Per-appointment audit trail panel |
| BRD 4.2, 4.6 | Workflow and lifecycle |
| Tech plan 5.2, 6.2, 8.4, 11.1, 11.2 | State rules, Aadhaar masking, TA permissions, routes, forms |

## 3. Dependencies

- Needs:
  - AUTH: `useSession()` (TA only).
  - API: `api.*`, `queryKeys.appointments.*`, `ApiError`, types `Appointment`, `AppointmentDetail`, `AppointmentInput`, `Variance`, `Correction`, `ScheduleHistory`, `AlertSummary`, `AuditEntry`, `Page<T>`.
  - TIME: `formatIST`, `toISTInput`, `fromISTInput`, `istToday`, `istDayRange`, `formatDuration`, `formatVariance`.
  - SCHEMA: `appointmentInputSchema`, `toAppointmentRequest`, `rescheduleSchema`, `cancelSchema`, `extendDurationSchema`, `applyServerFieldErrors`.
  - SHARED: `StatusBadge`, `VarianceLabel`, `MaskedAadhaar`, `ISTDateTime`, `ConfirmDialog`, `ReasonDialog`, `PageHeader`, `EmptyState`, `ErrorState`, `LoadingState`, `PersonCard`, `AlertStateBadge`.
  - UI: Table, Card, Tabs, Dialog, DatePicker, Calendar primitives, Select, Input, Textarea, Badge, Skeleton, Toast.
  - APP: `RequireRole roles={["ta"]}`, `AppShell`.
- Used by: APP routes. ALERT links to `/appointments/:id` from the TA read-only alerts page.

Backend: API-CONTRACT.md 3.3.

## 4. Folder contents

```
features/appointments/
  SPEC.md
  index.ts                          # AppointmentPages
  api.ts                            # query and mutation hooks
  messages.ts                       # strings, error mapping, field labels
  permissions.ts                    # getAppointmentActions(status) -> allowed actions + disabled reasons
  constants.ts                      # duration bounds 5..480, status filter list, default ranges
  hooks/
    useAppointmentFilters.ts        # filters in URL search params (except q)
    useExpectedDeparturePreview.ts  # display-only preview
  components/
    list/
      AppointmentFilters.tsx
      StatusFilterChips.tsx
      AppointmentTable.tsx          # >= 768 px
      AppointmentCard.tsx           # < 768 px
    calendar/
      CalendarToolbar.tsx           # Day | Week, prev, next, Today
      DayView.tsx
      WeekView.tsx
      CalendarItem.tsx
    form/
      AppointmentForm.tsx
      InterviewerFields.tsx
      IntervieweeFields.tsx
      AadhaarField.tsx              # input in create, masked + "Change" in edit
      ScheduleFields.tsx            # date/time pickers for interview and arrival, duration
      ExpectedDeparturePreview.tsx
      LockedFieldNote.tsx
    detail/
      AppointmentHeader.tsx
      AppointmentActions.tsx        # buttons by state
      ScheduleSummary.tsx
      VisitStatusPanel.tsx          # read-only
      AlertsPanel.tsx
      ScheduleHistoryList.tsx
      CorrectionsList.tsx
      AuditTrail.tsx
    dialogs/
      RescheduleDialog.tsx
      CancelDialog.tsx
      ExtendDurationDialog.tsx
  pages/
    AppointmentListPage.tsx         # /appointments (list and calendar toggle)
    AppointmentCreatePage.tsx       # /appointments/new
    AppointmentEditPage.tsx         # /appointments/:id/edit
    AppointmentDetailPage.tsx       # /appointments/:id
  __tests__/
```

`api.ts` exports: `useAppointmentsInfinite(params)`, `useAppointmentsCalendar(from, to)`, `useAppointment(id)`, `useCreateAppointment()`, `useUpdateAppointment(id)`, `useRescheduleAppointment(id)`, `useCancelAppointment(id)`, `useExtendDuration(id)`, `useAppointmentAudit(id)` (infinite).

## 5. Scope

In scope: TA-facing appointment screens, dialogs and the read-only visit and history panels.

Out of scope:
- Check-in, check-out and time correction controls (GATE, Security only). TA sees results only.
- Alert acknowledge and remarks (ALERT). TA sees alert state read-only here.
- Calculation of expected departure, variances, status, "today". The server owns them.
- Daily log and export (REPORT).
- Multiple interviewers or rounds in one appointment (out of scope in the BRD). A second round is a separate appointment. A "Create another for this interviewee" shortcut is not built.
- Interviewee-facing screens (BR-15).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| FE-APPT-01 | API hooks, messages, permissions | `api.ts` per section 4. Infinite list uses `useInfiniteQuery` with `getNextPageParam: p => p.next_cursor` and `limit=50`. Mutations invalidate `queryKeys.appointments.list(*)`, `calendar(*)` and `detail(id)`. `permissions.ts`: `getAppointmentActions(status) => { edit, reschedule, cancel, extendDuration: { allowed: boolean; reason?: string } }` per the matrix in 8.1. `messages.ts` has the error mapping in 8.5 | Matrix unit-tested for all five statuses. Hook types from generated types | API, TIME | M |
| FE-APPT-02 | List page `/appointments` | `AppointmentFilters`: date range (quick ranges Today, Tomorrow, This week, Past 7 days, All, plus custom from and to), status chips (All, Scheduled, Inside, Overdue, Completed, Cancelled mapped to `AppointmentStatus`), search box `q` (interviewee name or position), interviewer text filter. Filters except `q` live in the URL search params so the view is shareable. Desktop `AppointmentTable` columns: interview date and time (IST), interviewee and position, interviewer, expected arrival, `StatusBadge`, arrival (`VarianceLabel`, "Not arrived" when `visit` is null), departure (`VarianceLabel` or "Inside" or "-"). Below 768 px `AppointmentCard`. "Load more" button using the cursor. Row click opens `/appointments/:id`. "New appointment" button. List refetches on window focus and every 30 s while the tab is visible (BR-24, no SSE for TA) | Each filter changes the request params as in the contract. Loading skeleton, empty state ("No appointments match these filters", with a Clear filters button), error state with retry. Cursor paging appends without duplicates. Cancelled rows are shown with a muted style and text "Cancelled". Delay text shows exactly "On time", "Late by X min" or "Early by X min" | FE-APPT-01, SHARED | L |
| FE-APPT-03 | Calendar views | List page has a "List / Day / Week" toggle (`?view=`). `CalendarToolbar` with Previous, Next, Today and the visible range label. `DayView`: items of the selected IST day ordered by `interview_at`, grouped by hour, each `CalendarItem` shows time, interviewee, interviewer, `StatusBadge`. `WeekView`: seven day columns on 1024 px and wider, a day-by-day agenda list below that. Data from `GET /appointments/calendar?from&to` (max 42 days, the week view asks for 7). Day boundaries by `istDayRange`. Item click opens the detail. No drag and drop | Week starts on Monday (assumption A2). Items appear on the correct IST day even near midnight. Cancelled items are shown muted with text. Keyboard: arrow-free, all items are links in tab order. Works at 360, 768, 1280 px | FE-APPT-01 | L |
| FE-APPT-04 | Appointment form component | `AppointmentForm` with props `{ mode: "create" \| "edit"; defaultValues?; onSubmit; pending; serverError }`. Sections in order: A Interviewer (name*, employee ID*, department, email, phone), B Interviewee (full name*, phone*, email*, position*, Aadhaar last 4*), C Appointment (interview date* and time*, expected arrival date* and time*, duration in minutes*, expected departure preview). Uses `appointmentInputSchema` (IST date and time parts) and `toAppointmentRequest(values)`. `ExpectedDeparturePreview` shows "Expected departure (preview): 11:30 IST. Calculated by the server when you save, cannot be edited." Updates live from interview date, time and duration. Server field errors mapped to inputs with `applyServerFieldErrors`. Sticky submit bar on mobile | All mandatory fields marked and validated. Expected arrival after interview time blocked with a message. Duration outside 5 to 480 blocked. Aadhaar accepts exactly 4 digits, `inputMode="numeric"`, `autocomplete="off"`. There is no editable expected departure control and the request never contains `expected_departure_at` (test asserts the body). Labels, hints and errors linked with `aria-describedby` | SCHEMA, UI, TIME | L |
| FE-APPT-05 | Create page `/appointments/new` | Renders the form in create mode. Submit calls `POST /appointments`. On `201` navigate to the new detail page with a toast "Appointment created. It is now visible to Security." On `VALIDATION_ERROR` show field errors. Unsaved changes prompt on navigation away | Appointment appears in the list after creation. Double submit prevented. Leaving the dirty form asks for confirmation | FE-APPT-04 | S |
| FE-APPT-06 | Edit page `/appointments/:id/edit` | Loads `GET /appointments/{id}`. If status is not `scheduled`, redirect to the detail with the toast "This appointment is locked after check-in" (or the cancelled or completed variant). Form in edit mode: interviewer and interviewee fields editable. The schedule section is read-only text (interview time, expected arrival, duration) with a "Reschedule" button that opens `RescheduleDialog` (decision D2). `AadhaarField` in edit mode shows `MaskedAadhaar` and a "Change" button which reveals a 4-digit input. Submit sends **only changed fields** in `PATCH /appointments/{id}`, and `aadhaar_last4` only when the TA used "Change". Nothing changed disables the Save button. `INVALID_STATE` (checked in meanwhile) shows a blocking message and a button to the detail | Raw Aadhaar digits are never shown or prefilled. Patch body contains only dirty fields (test). Saving an appointment that Security just checked in shows the INVALID_STATE message and does not overwrite | FE-APPT-04, 09 | M |
| FE-APPT-07 | Detail page core `/appointments/:id` | `AppointmentHeader` (interviewee name, position, `StatusBadge`, created by and at). `ScheduleSummary`: interview date and time, expected arrival, duration (`formatDuration`), expected departure (server value). `PersonCard` for interviewer and interviewee with `MaskedAadhaar`. `VisitStatusPanel` (read-only): "Not checked in yet" or check-in time with `VarianceLabel`, recorded by, check-out time with `VarianceLabel` or "Still inside", recorded by, a "Time corrected" tag with a pointer to the corrections list when `was_corrected`. For `cancelled` show the cancel reason in a notice. `AppointmentActions` per the matrix. Refetches every 30 s while status is `checked_in` or `pending_checkout` and the tab is visible | Every field in API-CONTRACT.md 2.2 for `Appointment` is displayed or deliberately omitted (list in the PR). No control that edits visit data exists. Not-found shows a Not Found state. Layout stacks to one column on mobile | FE-APPT-01, SHARED | M |
| FE-APPT-08 | Detail panels: history, corrections, alerts, audit | `ScheduleHistoryList` (previous interview time, arrival, duration, changed by, changed at, reason). `CorrectionsList` (field Arrival or Departure, old value, new value, reason, corrected by, at). `AlertsPanel` (from `alerts[]`: state badge, first raised, repeat count, acknowledged by and at, remarks, cleared reason) and the current `open_alert` highlighted with link to `/alerts`. `AuditTrail` (tab "Audit trail", lazy: loads `GET /appointments/{id}/audit` on first open, "Load more" by cursor). Audit entries show a readable action label from the map in `messages.ts`, actor name or "System", time, and a summary built only from whitelisted `data` keys (old and new times, status, reason code). Unknown keys are ignored | Each panel has empty text ("No changes yet"). Audit loads only when its tab opens. All times IST via `ISTDateTime`. Free-text reasons are rendered as text (no HTML) | FE-APPT-07 | M |
| FE-APPT-09 | Reschedule dialog | `RescheduleDialog` props `{ appointment; open; onOpenChange }`. Fields: interview date and time, expected arrival date and time, duration (all prefilled from current values), reason (optional, 500 max, hint "Do not enter personal details"). Uses `rescheduleSchema` (expected arrival not after interview time, duration 5 to 480). Shows the departure preview. Disabled Save until something changed. Calls `POST /appointments/{id}/reschedule`. Success: toast "Rescheduled. Security sees the new time.", history list refreshed. Only openable when status is `scheduled` | Previous schedule appears in history after save. INVALID_STATE closes the dialog, refetches and shows the explanation (8.5) | FE-APPT-04, 07 | M |
| FE-APPT-10 | Cancel dialog | `CancelDialog` built on `ReasonDialog` with `required`, `maxLength=500`, title "Cancel this appointment?", helper "The appointment is removed from Security's list. It stays in history." Calls `POST /appointments/{id}/cancel {reason}`. Destructive button style "Cancel appointment". Only for `scheduled` | Empty or whitespace-only reason blocked. After success the detail shows status Cancelled and the reason | FE-APPT-07 | S |
| FE-APPT-11 | Extend duration dialog | `ExtendDurationDialog` props `{ appointment; open; onOpenChange }`. Shows current duration, one input "New total duration (minutes)", client rule: integer, greater than current, at most 480. Preview of the new expected departure. Helper: "Expected departure and the alert time are recalculated." Calls `POST /appointments/{id}/extend-duration {duration_min}`. Offered only when status is `checked_in` or `pending_checkout`. Maps `DURATION_NOT_INCREASED` onto the field | New value not greater than current blocked client-side and, if it reaches the server, shown on the field. After success the detail shows the new expected departure and alert state from the server | FE-APPT-07 | S |
| FE-APPT-12 | Tests: unit and component | Section 10 | All listed cases pass, folder coverage 80% or more | all above, TEST | M |
| FE-APPT-13 | Tests: E2E and accessibility | Playwright cases from section 10 added to the TEST module suite | Cases pass on Chromium desktop and the mobile viewport. `axe` has no serious or critical issues | FE-APPT-12, TEST | M |

## 7. Interfaces

Exports from `index.ts`: `AppointmentPages` = `{ List, Create, Edit, Detail }` route elements.

Endpoints used: `GET /appointments`, `GET /appointments/calendar`, `POST /appointments`, `GET /appointments/{id}`, `PATCH /appointments/{id}`, `POST /appointments/{id}/reschedule`, `POST /appointments/{id}/cancel`, `POST /appointments/{id}/extend-duration`, `GET /appointments/{id}/audit`.

Query keys: `queryKeys.appointments.list(params)`, `.calendar(from, to)`, `.detail(id)`, `.audit(id)`.

Routes: `/appointments`, `/appointments/new`, `/appointments/:id`, `/appointments/:id/edit` (TA only).

Cross-module links: from `/alerts` (ALERT) to `/appointments/:id`. APPT does not import from other features.

## 8. Rules, validation and edge cases

### 8.1 Actions by status (BR-19 to BR-22, tech plan 5.2)

| Status | Edit | Reschedule | Cancel | Extend duration | Disabled reason text shown |
|---|:-:|:-:|:-:|:-:|---|
| `scheduled` | yes | yes | yes | no | Extend: "Available after check-in" |
| `checked_in` | no | no | no | yes | "Locked after check-in. You can only extend the duration." |
| `pending_checkout` | no | no | no | yes | same as above |
| `completed` | no | no | no | no | "Visit completed. Nothing can be changed." |
| `cancelled` | no | no | no | no | "Cancelled. Nothing can be changed." |

Hidden buttons are replaced by one muted line with the reason. The server enforces the same rules.

### 8.2 Wireframe: create form (desktop, `/appointments/new`)

```
New appointment
+-- A. Interviewer ------------------------------------------------------+
| Name *            [______________]   Employee ID * [____________]      |
| Department        [______________]   Email         [____________]      |
| Phone             [______________]                                     |
+-- B. Interviewee -----------------------------------------------------+
| Full name *       [______________]   Position *    [____________]      |
| Contact number *  [______________]   Email *       [____________]      |
| Aadhaar last 4 *  [____]  (only the last 4 digits are stored)          |
+-- C. Appointment -----------------------------------------------------+
| Interview date *  [01 Dec 2026]      Interview time * [10:30]          |
| Expected arrival date * [01 Dec 2026] Expected arrival time * [10:15]  |
| Duration (min) *  [60]                                                 |
| Expected departure (preview): 11:30 IST                                |
|   Calculated by the server when you save. It cannot be edited.         |
+------------------------------------------------------------------------+
                                        [ Cancel ]   [ Save appointment ]
```

Edit mode differs in section C (read-only values, "Reschedule" button) and in the Aadhaar row (`XXXX-XXXX-1234  [Change]`).

### 8.3 Wireframe: detail page

```
Anita Rao, Backend Engineer                    [Scheduled]  [Edit] [Reschedule] [Cancel]
Created by S. Mehta, 28 Nov 2026 16:02
+-- Schedule ------------------+  +-- Visit status (read-only) -----------------+
| Interview  01 Dec, 10:30     |  | Not checked in yet                          |
| Exp. arrival 10:15           |  | -- or --                                    |
| Duration   1 h               |  | Arrived 10:22   On time                     |
| Exp. departure 11:30         |  |   recorded by R. Patil                      |
+------------------------------+  | Left 11:50      Late by 20 min              |
| Interviewer / Interviewee    |  +---------------------------------------------+
[ Schedule history ] [ Corrections ] [ Alerts ] [ Audit trail ]
```

### 8.4 Validation (client mirrors, server is authoritative)

| Field | Rule |
|---|---|
| Interviewer name, employee ID | Required, trimmed, 1 to 100 characters. Employee ID is free text (BRD 6.2, open item 8) |
| Interviewer department, email, phone | Optional. Email format checked when present |
| Interviewee full name, position | Required, 1 to 150 characters |
| Interviewee phone | Required. 7 to 15 digits, optional leading `+`, spaces and dashes ignored (assumption A3) |
| Interviewee email | Required, valid format |
| Aadhaar last 4 | Required in create. Exactly 4 digits. Never shown raw after save |
| Interview date and time | Required, IST |
| Expected arrival date and time | Required, must not be after the interview time |
| Duration | Required integer 5 to 480 (minutes) |
| Reschedule reason, cancel reason | Cancel: required, 1 to 500, not blank. Reschedule: optional, up to 500 |
| Extend duration | Integer, greater than the current duration, at most 480 |

All dates and times are collected as IST date and time and converted with `fromISTInput`. The user's PC time zone has no effect.

### 8.5 Error mapping (`messages.ts`)

| Code | Behaviour |
|---|---|
| `VALIDATION_ERROR` | Field messages on inputs, summary at the top of the form |
| `INVALID_STATE` (`details.status`) | Close the dialog or block the form, refetch the appointment, show: "This appointment is now {status label}. {what is still allowed}" using the matrix in 8.1. Example: "Security has already checked this person in. You can only extend the duration now." |
| `DURATION_NOT_INCREASED` | Message on the duration field: "Enter a duration longer than the current {n} min" |
| `NOT_FOUND` | Not Found state with a link back to the list |
| `FORBIDDEN` | Forbidden page (should not happen for TA) |
| `UNAUTHENTICATED` | Handled globally by APP |
| `NETWORK_ERROR`, `INTERNAL_ERROR` | `ErrorState` with retry and request ID |
| anything else | Server message plus "Reference: {requestId}" |

### 8.6 Other rules

- The client never sends `expected_departure_at`, `status`, or any timestamp for visits.
- Cancelled appointments stay in the list and detail (BR-21). The status filter "Cancelled" reveals them. The default view includes them, muted.
- A TA who opens an appointment that Security checked in a moment ago sees the new status on the next refetch. Mutations always refetch the detail after an `INVALID_STATE`.
- Concurrency between two TA users: there is no version check (see 12 item 6). The detail refetch after every mutation reduces the window.
- Free-text reasons carry the hint "Do not enter personal details".

## 9. Security, privacy and audit

- TA only. The server enforces roles. The route guard is for UX.
- Aadhaar: only `aadhaar_masked` is rendered. The `aadhaar_last4` input exists only in create mode and after "Change" in edit mode, is never prefilled, is excluded from console and error logging, and the form state is cleared on unmount.
- No PII in the URL: the name search `q` is held in component state, not in the address bar (see 12 item 5). Appointment IDs in URLs are UUIDs.
- No `dangerouslySetInnerHTML`. Reasons and remarks are rendered as text.
- Audit rows (`appointment.create`, `appointment.update`, `appointment.reschedule`, `appointment.cancel`, `appointment.extend_duration`) are written by the backend.

## 10. Testing requirements

Vitest + React Testing Library + MSW:

| Area | Cases |
|---|---|
| `permissions.ts` | The 5-status matrix in 8.1 including reasons |
| List | Each filter produces the expected query string. Cursor "Load more" appends and stops when `next_cursor` is null. Empty, error and loading states. Cancelled row muted with text. `visit = null` shows "Not arrived". Variance texts for on time, late and early. Mobile cards below 768 px. 30 s refetch with fake timers |
| Calendar | Items placed on the correct IST day, including `23:30 IST` and `00:15 IST` cases. Prev, next, today. Week requests a 7-day range. Day and week toggle |
| Form | Mandatory validation per field. Arrival after interview blocked. Duration 4 and 481 blocked, 5 and 480 accepted. Aadhaar 3, 5 digits and letters blocked. Request body has no `expected_departure_at` and no `status`. Preview updates with date, time, duration and is labelled preview. Server `fields` errors land on the right inputs. Date and time conversion uses `+05:30` even if the test runner time zone is `America/New_York` |
| Edit | Non-`scheduled` status redirects. Masked Aadhaar shown, "Change" reveals the input, PATCH contains only dirty fields and `aadhaar_last4` only after "Change". INVALID_STATE on save shows the message and keeps data |
| Detail | Each status renders the right actions and the visit panel. Cancelled shows reason. Panels' empty states. Audit loads lazily on tab open and paginates. 30 s refetch only while checked in or overdue |
| Dialogs | Reschedule: prefilled, disabled until changed, validation, success refreshes history. Cancel: blank reason blocked, success. Extend: not greater than current blocked, `DURATION_NOT_INCREASED` mapping, offered only after check-in |
| Accessibility | `axe` on list, calendar, form, detail, each dialog. Focus returns to the trigger after a dialog closes |
| E2E (TEST module) | TA creates an appointment and sees it in the list and in the calendar. TA edits interviewer details. TA reschedules and sees history. TA cancels with a reason and it is muted in the list. After Security checks in, TA sees "Inside" and arrival delay without reload (30 s refetch or manual refresh), edit buttons are gone, extend duration works. Mobile viewport create flow |

## 11. Definition of Done

- [ ] FE-APPT-01 to FE-APPT-13 merged with acceptance criteria ticked.
- [ ] Global DoD in FE/SPEC.md Section 6 met.
- [ ] No editable expected-departure control. No request carries it (asserted by a test).
- [ ] No raw Aadhaar digits visible after save, in the DOM, console or cache dumps.
- [ ] Every action's visibility matches section 8.1 and the server's `INVALID_STATE` rules.
- [ ] Reviewed by the backend `appointments` owner for payload alignment.

## 12. Open items, decisions and assumptions

| # | Item | Note |
|---|---|---|
| D1 | Expected departure preview | Decision: show a clearly labelled client-side preview (interview time plus duration, "preview, calculated by the server on save") so TA can sanity check the input, and show only the server value after save. The preview is display-only and is never sent. The client computes it with millisecond arithmetic on the `fromISTInput` result and formats with `formatIST`. If InfoSec or the BA objects to any client-side calculation, remove `ExpectedDeparturePreview` (one component) and nothing else changes |
| D2 | Edit versus reschedule | API-CONTRACT.md says `PATCH` accepts "any `AppointmentInput` fields" but "does not change interview time or arrival". It does not say whether `duration_min` is accepted. Decision: the edit page changes only interviewer and interviewee fields. All schedule fields (interview time, expected arrival, duration) change through Reschedule, which takes all three and writes history (BR-20). Please clarify in the contract |
| A1 | Default list range | BRD gives none. Default: `date_from = today`, no `date_to`, sorted as the contract says (`interview_at` desc). Quick ranges let TA change it. Confirm with TA |
| A2 | Week start | Monday. Confirm |
| A3 | Phone format | BRD only says "contact number". Client accepts 7 to 15 digits with optional `+`. Align with the backend validation |
| A4 | TA live updates | The contract gives the SSE stream to Security only, so TA screens poll every 30 s while visible. Confirm this is acceptable for BR-24 |
| A5 | Past-dated appointments | The contract does not forbid an `interview_at` in the past, and the client does not block it. The E2E alert journey in the TEST module depends on that. Confirm with the backend `appointments` owner |
| 5 | PII in query strings | `GET /appointments?q=` puts an interviewee name in the URL (access logs). The frontend keeps `q` out of the address bar, but the request still carries it. Proposal for the contract: accept `q` in a POST search body, or confirm Nginx and application logs mask `q`. Same issue as in the GATE spec (there it is avoided by filtering client-side) |
| 6 | No concurrency token | The contract mentions optimistic concurrency under `CONFLICT` but `Appointment` has no `version` and `PATCH` has no `If-Match`. Two TA users editing at once means last write wins. Proposal: use `updated_at` as an `If-Match` style precondition |
| 7 | Audit `data` keys | The contract does not list which keys each audit action puts in `AuditEntry.data`. The UI whitelists `old_*`, `new_*`, `status`, `reason_code`. The `audit` module should publish the key list per action |
| 8 | Extend duration side effects | Text and the alert-closing note assume tech plan 5.2 and 19.3 (a `Pending Checkout` appointment returns to `Checked-in` if the new trigger is in the future). Still marked "to confirm" there |
| 9 | Interviewer free text | Employee ID has no validation against HR (BRD open item 8). The form accepts any non-empty text |
