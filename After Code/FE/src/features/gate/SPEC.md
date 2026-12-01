# Gate feature (FE/src/features/gate/)

| Item | Detail |
|---|---|
| Module ID | GATE |
| Path | FE/src/features/gate/ |
| Layer | Frontend |
| Roadmap phase | 3 |
| Suggested skills | React, TanStack Query, mobile-first and touch-friendly UI, accessible dialogs and bottom sheets, time handling |
| Status | Not started |

## 1. Purpose

The Security gate-desk screens: today's appointments with search and status chips, the check-in and check-out confirmation dialog (with the details and masked Aadhaar for physical-card verification), the "currently inside" list, and the time-correction dialog.

This is the busiest screen in the product. It is used on a phone, tablet or PC at the gate, often one-handed and in a hurry. Check-in and check-out must take **two taps from the list**: the row button, then one confirm button. The screens never send a time. The server stamps check-in and check-out.

## 2. Traceability

| BR | Where it shows up |
|---|---|
| BR-07 | New appointments appear on the list through SSE `appointment.created` (refetch) |
| BR-08 | Verification block in the check-in dialog (details and masked Aadhaar to compare with the physical card) |
| BR-09 | Check-in button on today's list. `CHECKIN_WRONG_DATE` handling |
| BR-10 | Arrival delay shown after check-in (`VarianceLabel`: On time, Late by X min, Early by X min) |
| BR-11, BR-26 | Check-out action and departure variance |
| BR-25 | Today's list with search by interviewee name or phone number |
| BR-27 | `/gate/inside` live list |
| BR-28 | Time-correction dialog with mandatory reason, history of corrections |
| BR-29 | Visit shown as Completed only after the server returns `completed` |
| BRD 4.3, 4.4, 9 (Usability) | Arrival and departure workflow, few steps at a gate desk |
| Tech plan 5.3, 6.2, 11.1, 11.2 | Server time only, in-memory search, gate-desk usability |

## 3. Dependencies

- Needs:
  - AUTH: `useSession()` (Security only).
  - API: `api.*`, `ApiError`, `queryKeys.gate.today(q, status)`, `gate.appointment(id)`, `gate.inside`, `gate.corrections(id)`, types `Appointment`, `Correction`, `Variance`.
  - TIME: `formatIST`, `istToday`, `toISTInput`, `fromISTInput`, `useNow`, `useServerClock`, `formatVariance`, `minutesBetween`, `formatDuration`.
  - SCHEMA: `correctionSchema`, `applyServerFieldErrors`.
  - SHARED: `StatusBadge`, `VarianceLabel`, `MaskedAadhaar`, `ISTDateTime`, `PersonCard`, `ReasonDialog`, `ConfirmDialog`, `EmptyState`, `ErrorState`, `LoadingState`, `PageHeader`.
  - UI: Sheet (bottom sheet on phones), Dialog, Button (min height 44 px), Input, Select, Textarea, Tabs, Badge, Toast.
  - APP: `SecurityLayout` (mounts `useAlertStream`, `AlertBanner`, `ConnectionIndicator`), `RequireRole roles={["security"]}`.
  - SSE (through `SecurityLayout`): invalidates `queryKeys.gate.today(*)` and `queryKeys.gate.inside` on `appointment.*`, `visit.updated` and `alert.*` events. GATE itself does not open an `EventSource`.
- Used by: APP routes. ALERT links to `/gate?open=<appointmentId>&action=check-out` (deep link, see FE-GATE-09).

Backend: API-CONTRACT.md 3.4. Events: 4.

## 4. Folder contents

```
features/gate/
  SPEC.md
  index.ts                           # GatePages, useTodayAppointments
  api.ts                             # hooks
  messages.ts                        # strings, error mapping
  gateStatus.ts                      # status chip definitions + filter predicate
  search.ts                          # matchesQuery(appointment, query): name and phone matching
  hooks/
    useTodayAppointments.ts          # list + client filter + counts
    useGateDeepLink.ts               # ?open=<id>&action=
    useVisitAction.ts                # shared mutation wrapper for check-in/out, error handling
  components/
    GateSearchBox.tsx
    StatusChips.tsx
    TodayList.tsx
    TodayRow.tsx                     # table row (>= 768 px)
    TodayCard.tsx                    # card (< 768 px)
    VisitDialog.tsx                  # shell: Dialog on desktop, Sheet on phone
    CheckInContent.tsx               # verification + confirm
    CheckOutContent.tsx              # summary + optional remarks + confirm
    VerifyBlock.tsx                  # interviewee, interviewer, masked Aadhaar
    ActionResultNote.tsx             # post-action confirmation line
    InsideList.tsx
    InsideRow.tsx
    TimeCorrectionDialog.tsx
    CorrectionHistory.tsx
  pages/
    GateTodayPage.tsx                # /gate
    InsidePage.tsx                   # /gate/inside
  __tests__/
```

`api.ts` exports: `useTodayQuery()`, `useGateAppointment(id, { enabled })`, `useCheckIn()`, `useCheckOut()`, `useInsideQuery()`, `useCorrections(id, { enabled })`, `useCorrectTime(id)`.

## 5. Scope

In scope: the two Security pages, the check-in, check-out and correction dialogs, search and filters on today's list.

Out of scope:
- The alerts screen at `/gate/alerts`, the alert banner, sound, connection indicator (ALERT).
- The SSE connection itself (SSE module, mounted by APP).
- Walk-in registration (out of scope in the BRD). If a person has no appointment, the UI has no way to add one.
- Any search across other dates. The list is today only (tech plan 6.2).
- Creating or editing appointments (APPT, TA only).
- Computing delay, variance or status on the client. The UI displays the API values.

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| FE-GATE-01 | API hooks, messages, status mapping, search | `api.ts` hooks. `useTodayQuery` calls `GET /gate/today` **without** `q` (decision D1) and returns `{ items, server_time }`, `refetchOnWindowFocus: true`. `gateStatus.ts` defines chips: All, Scheduled (`scheduled`), Inside (`checked_in`), Overdue (`pending_checkout`), Completed (`completed`) and a predicate. `search.ts` `matchesQuery`: name is case-insensitive, trimmed, every space-separated token must be contained. Phone: strip non-digits from the query, match when 3 or more query digits are contained in the digits of the phone. Empty query matches all. `messages.ts` holds the error mapping in 8.4 | `matchesQuery` unit-tested for names, partial names, phone with spaces, dashes, `+91`. Status predicate tested for all statuses | API, TIME | M |
| FE-GATE-02 | Today page `/gate` | Layout per wireframe 8.1. `GateSearchBox` is a large input (height 48 px) with `autoFocus` on load, `type="search"`, `inputMode="search"`, placeholder "Search name or phone", clear button, `aria-label`. `StatusChips` with counts, horizontally scrollable on phones, selection state as `aria-pressed`. Rows (desktop and tablet table) and cards (phone): interviewee name and position, phone (second line), interviewer name, expected arrival time (IST), `StatusBadge` (size `lg`), arrival `VarianceLabel` when present, and one big action button: "Check in" (status `scheduled`), "Check out" (`checked_in`, `pending_checkout`), none for `completed` (shows departure time instead). Tapping the row body opens details read-only (the same dialog without an action for completed). Header shows today's IST date and a live count. Loading skeleton, empty state ("No interviews scheduled for today"), search-empty state ("No match. Check the spelling or the phone number"), error state with retry | The list filters as the user types (no request per keystroke). Search and chip combine. Counts reflect the full list, not the filtered one. Cancelled appointments never appear (the server excludes them). Typing a phone number with spaces finds the person. Lighthouse touch target audit passes (44 px or larger) | FE-GATE-01, SHARED | L |
| FE-GATE-03 | Server clock, midnight rollover, live refresh | `useServerClock(server_time)` is used for all "now" displays. When the IST date of the server clock differs from the date the list was loaded for, refetch automatically and clear the status chip (handles the gate PC staying open past midnight). Query invalidation from SSE comes through `SecurityLayout`. When the connection indicator reports `polling`, no extra work is needed here | Fake-timer test: crossing IST midnight triggers one refetch. A PC clock that is 10 minutes wrong does not change displayed minutes (uses server offset) | FE-GATE-02, TIME | S |
| FE-GATE-04 | Check-in dialog | `VisitDialog` (Dialog at 768 px and wider, bottom Sheet below that, full height on 360 px). Opening it for `scheduled` renders `CheckInContent`: calls `GET /gate/appointments/{id}` (audited as a verification view) with the list item as placeholder data. `VerifyBlock` shows, in this order: interviewee name (large), position, phone, email, **Aadhaar `MaskedAadhaar` in large type with the label "Compare with the Aadhaar card"**, then interviewer name, employee ID, department, interview time, expected arrival. One primary button "Confirm check-in" (full width, 48 px) and a secondary "Cancel". Button disabled while pending. On success: close, toast "Checked in at {time IST}. {Late by 7 min}", row updates from the response without waiting for the SSE event, focus returns to the search box. No timestamp is sent | Tap 1 "Check in" on the row, tap 2 "Confirm check-in". Aadhaar is the most prominent field. Request has no body time (asserted). Double tap on confirm sends one request. The delay text shown in the toast comes from `visit.arrival_variance` | FE-GATE-02, 01 | M |
| FE-GATE-05 | Check-out dialog | `CheckOutContent` for `checked_in` and `pending_checkout`. Uses the list item (no extra GET). Shows interviewee name, arrival time with `VarianceLabel`, expected departure, "Inside for N min" (display only, from `visit.actual_arrival_at` and the server clock offset, see item 8 in section 12), and when `open_alert` exists a red note "Overdue alert is active. Checking out clears it." Optional "Remarks" textarea (max 1000, hint "Do not enter personal details"). Primary button "Confirm check-out". On success: toast "Checked out at {time}. {Left 20 min late}", row becomes Completed, the alert state refreshes. Calls `POST /gate/appointments/{id}/check-out { remarks? }` | Alert note shown only when `open_alert` is not null. After success the appointment shows `Completed` and the departure variance. Remarks are optional and only sent when not empty | FE-GATE-04 | M |
| FE-GATE-06 | Conflict and error handling | `useVisitAction` wraps the mutations. On the codes in 8.4: close the dialog, refetch today and inside, show the explanation toast or inline note. On `NETWORK_ERROR` after a mutation, keep the dialog open and show: "No answer from the server. The action may have been recorded. Check the list before trying again" with a "Refresh list" button that refetches and closes if the state changed. Never retry mutations automatically | Each row of the table in 8.4 has a test. Mutation is never auto-retried (`retry: 0`) | FE-GATE-04, 05 | M |
| FE-GATE-07 | Inside page `/gate/inside` | `GET /gate/inside`. Header "Inside the office: N". Rows: interviewee, interviewer, arrived at (IST), expected departure, **"Inside for 1 h 12 min"** which ticks every 30 s as `minutes_inside` plus time elapsed since `server_time` (`useServerClock`), `StatusBadge` (Inside or Overdue), "Check out" button opening `VisitDialog`. Order: Overdue first, then longest inside first (decision A2). Empty state: "Nobody is inside right now". Refreshes on SSE events and window focus | Counter increases without a refetch. Overdue rows are visually and textually distinct (badge text, not colour only). Check-out from here removes the row | FE-GATE-05, 03 | M |
| FE-GATE-08 | Time-correction dialog | Opened from a "Correct time" item in the row menu (rows with a visit: `checked_in`, `pending_checkout`, `completed`) and from the check-out dialog's footer link. `TimeCorrectionDialog` props `{ appointment; open; onOpenChange }`. Fields: "What to correct" (radio: Arrival, Departure; Departure disabled when there is no departure), read-only "Currently recorded" value in IST, "New time" date and time inputs in IST (date prefilled with the appointment date), "Reason" textarea (required, 1 to 500, hint "Do not enter personal details"). Client hints (server decides, see section 12 item 4): new arrival not after the recorded departure, new departure not before the recorded arrival, new time not in the future (server clock). Calls `POST /gate/appointments/{id}/corrections {field, new_value, reason}` with `new_value` from `fromISTInput`. Below the form `CorrectionHistory` (from `GET /gate/appointments/{id}/corrections`, loaded when the dialog opens): old to new, reason, who, when. Success toast "Time corrected. The change is logged." | Reason is mandatory. Server `fields` errors appear on `new_value` and `reason`. History shows the new entry after save. Variance labels on the row update from the response | FE-GATE-02, SCHEMA | L |
| FE-GATE-09 | Deep link support | `useGateDeepLink`: on `/gate?open=<appointmentId>&action=check-out` (also `check-in`, `correct`), when the list has loaded, open the matching dialog, then remove both params from the URL (`replace`). Unknown or not-today ID shows a toast "That appointment is not on today's list" | ALERT's "Go to check-out" link opens the check-out dialog directly. The params are gone from the address bar after it opens. Appointment IDs are UUIDs (no PII in the URL) | FE-GATE-05, 08 | S |
| FE-GATE-10 | Responsive and touch pass | Verify at 360, 768, 1280 px. Phone: single column cards, sticky search and chips, action button inside the card at the bottom right, bottom sheet dialog with the primary button pinned. Tablet: two-column cards or table. Desktop: table with row hover. All interactive targets 44 px or larger. No horizontal scroll. Text 16 px or larger in inputs (prevents iOS zoom). Landscape phone tested | Manual checklist in the PR with screenshots at three widths. Playwright mobile project passes the check-in journey one-handed (tap targets inside the thumb zone is a manual check) | FE-GATE-02 to 08 | M |
| FE-GATE-11 | Tests: unit and component | Section 10 | Cases pass, folder coverage 80% or more | all above, TEST | M |
| FE-GATE-12 | Tests: E2E and accessibility | Playwright cases from section 10 | Pass on Chromium desktop and the mobile project. `axe` no serious or critical issues | FE-GATE-11, TEST | M |

## 7. Interfaces

Exports from `index.ts`:

| Export | Meaning |
|---|---|
| `GatePages` | `{ Today, Inside }` route elements |
| `useTodayAppointments()` | `() => { items: Appointment[]; filtered: Appointment[]; counts: Record<StatusChipKey, number>; query: string; setQuery; chip: StatusChipKey; setChip; isLoading; error; serverTime }` |

Endpoints used: `GET /gate/today`, `GET /gate/appointments/{id}`, `POST /gate/appointments/{id}/check-in`, `POST /gate/appointments/{id}/check-out`, `GET /gate/inside`, `POST /gate/appointments/{id}/corrections`, `GET /gate/appointments/{id}/corrections`.

Query keys: `queryKeys.gate.today(q, status)` (the page always passes empty `q` and `undefined` status, see D1), `.appointment(id)`, `.inside`, `.corrections(id)`.

Routes: `/gate`, `/gate/inside` (Security only). `/gate/alerts` belongs to ALERT.

Deep link: `/gate?open=<appointmentId>&action=check-in|check-out|correct`.

## 8. Rules, validation and edge cases

### 8.1 Wireframes

Today list (phone, 360 px):

```
+--------------------------------+
| Today, Tue 01 Dec  (Live)      |   <- ConnectionIndicator from layout
| [!] 2 overdue alerts           |   <- AlertBanner from layout (persistent)
| [ Search name or phone   (x) ] |
| (All 12)(Sched 5)(Inside 4)    |
| (Overdue 1)(Done 2)  <scroll>  |
+--------------------------------+
| Anita Rao        [ SCHEDULED ] |
| Backend Engineer               |
| 98xxxxxx01                     |
| Interviewer: M. Shah           |
| Expected 10:15                 |
|            [   Check in      ] |
+--------------------------------+
| Vikram Joshi     [   INSIDE  ] |
| ... Arrived 09:58  Early 2 min |
|            [   Check out     ] |
+--------------------------------+
```

Check-in dialog (bottom sheet on phone, dialog on desktop):

```
+------------------------------------+
| Check in                       [x] |
| ANITA RAO                          |
| Backend Engineer                   |
| Phone 98xxxxxx01  anita@mail.com   |
|                                    |
| Compare with the Aadhaar card      |
|   XXXX-XXXX-1234                   |   <- large type
|                                    |
| Interviewer  M. Shah (EMP4021)     |
| Interview 10:30   Expected 10:15   |
|                                    |
| [        Confirm check-in        ] |
| [ Cancel ]                         |
+------------------------------------+
```

Desktop uses the same content in a table list: columns name, position, interviewer, expected arrival, status, arrival, action.

### 8.2 Status chips and display

| Chip | Includes API status | Badge text |
|---|---|---|
| All | all except `cancelled` (not returned) | |
| Scheduled | `scheduled` | Scheduled |
| Inside | `checked_in` | Inside |
| Overdue | `pending_checkout` | Overdue |
| Completed | `completed` | Completed |

"Overdue" is the API status `pending_checkout`. The client does not decide on its own that someone is overdue.

### 8.3 Search

- Runs on the already-loaded list. No request, no PII in a URL (decision D1).
- Name: case-insensitive, all tokens must occur. Phone: digits only, 3 digits or more.
- Selecting a chip and typing combine with AND.
- The input keeps its text after an action. Focus returns to it after a dialog closes.

### 8.4 Error mapping for visit actions (`messages.ts`)

| Code (`details.status` if given) | Where it can occur | Behaviour |
|---|---|---|
| `CHECKIN_WRONG_DATE` | Check-in | Close dialog, refetch. Message: "Check-in is allowed only on the interview date. This appointment is not for today." |
| `ALREADY_CHECKED_IN` | Check-in | Close dialog, refetch. "This person is already checked in (another desk may have done it). The list was refreshed." |
| `ALREADY_CHECKED_OUT` | Check-out | Close dialog, refetch. "This person is already checked out. The list was refreshed." |
| `INVALID_STATE` | Both | Close dialog, refetch. "This appointment is now {status label}, so it cannot be {checked in / checked out}." If status is `cancelled`: "TA cancelled this appointment." |
| `NOT_FOUND` | Any | Close dialog, refetch. "This appointment no longer exists on today's list." |
| `VALIDATION_ERROR` | Correction | Field messages on `new_value` and `reason` |
| `UNAUTHENTICATED` | Any | Global redirect by APP. Unsent remarks are lost (acceptable) |
| `RATE_LIMITED` | Any | "Too many requests. Wait a moment and try again." |
| `NETWORK_ERROR` | Mutations | Keep the dialog, show the "may have been recorded" message and Refresh list. No automatic retry |
| anything else | Any | Server message plus "Reference: {requestId}" |

### 8.5 Other rules

- **Server time only.** The client never creates or sends a check-in or check-out timestamp (BR-09, tech plan 5.3). Only corrections send a time, with a reason.
- Early arrival on the same day is allowed. The UI shows "Early by X min" and does not block it.
- A completed visit has no action button. Corrections are still available from the row menu.
- The check-out dialog is available for `pending_checkout` too. Checking out clears the alert (BR-31). The UI never offers "clear alert" without check-out.
- The correction dialog does not change the appointment status. Status stays whatever the server says.
- Inside minutes: `minutes_inside + floor((serverNow - fetchedServerTime) / 60 s)`. Recomputed from the offset-corrected clock. It never shows negative values.
- After an action, the row is updated from the mutation response and the lists are invalidated so SSE and the response agree.
- Escape closes dialogs. The primary button is the default focus target for check-in (so Enter confirms after the Aadhaar was compared). For check-out the remarks field is not focused.

## 9. Security, privacy and audit

- Security only. The server enforces roles. The route guard is for UX.
- Aadhaar appears only as `aadhaar_masked`. The check-in dialog open is audited by the server (`visit.verify_view`). The UI therefore calls `GET /gate/appointments/{id}` only when the check-in dialog opens, not for each row render.
- No PII in URLs: the search never goes into the address bar or the request. The deep link carries only an appointment UUID.
- No PII in console logs or error reports. Remarks and reasons carry the hint "Do not enter personal details".
- The shared gate PC: on logout the query cache is cleared (AUTH).
- Audit rows (`visit.verify_view`, `visit.check_in`, `visit.check_out`, `visit.correction`) are written by the backend.

## 10. Testing requirements

Vitest + React Testing Library + MSW (fake timers where noted):

| Area | Cases |
|---|---|
| `search.ts` | "anita", "ANITA rao", "rao anita", "98765", "98 765", "+91 98765 43210", 2-digit query not matching phones, empty query, name with extra spaces |
| Today page | Loading, empty, search-empty, error with retry. Search autofocus on mount. Chip counts. Chip plus search combine. Action button per status (Check in, Check out, none). `server_time` midnight crossing triggers a refetch (fake timers). No request contains `q` |
| Check-in dialog | Opens and calls `GET /gate/appointments/{id}` once. Shows masked Aadhaar with the label. Confirm sends one POST with no timestamp in the body. Double click sends one request. Success toast shows the variance text from the response (late, early, on time). Focus returns to the search box |
| Check-out dialog | Alert note only with `open_alert`. Remarks optional and trimmed, omitted when empty. Success shows departure variance. Row becomes Completed |
| Errors | One test per row of 8.4 including `NETWORK_ERROR` (dialog stays open, no auto retry, Refresh list works) |
| Inside page | Counter ticks with fake timers using the server offset. Overdue first ordering. Check-out removes the row. Empty state |
| Correction | Reason required. Departure option disabled without a departure. Client hints for order and future time. `fromISTInput` conversion is `+05:30`. History list. Server field errors placement |
| Deep link | `open` and `action` params open the right dialog and are removed. Unknown ID shows the toast |
| Responsive | At 360 px cards and a bottom sheet, at 1280 px a table and a dialog (RTL with matchMedia mocks). Buttons have minimum height 44 px |
| Accessibility | `axe` on both pages and each dialog. Dialog focus trap, Escape, focus return. Badges contain text |
| E2E (TEST module) | Core journey steps: Security searches by name then by phone, verifies and checks in (Late and Early cases), sees the person on `/gate/inside`, checks out, status Completed, TA sees it read-only. Double check-in from two browser contexts: second gets the `ALREADY_CHECKED_IN` message. Time correction with reason is visible in the corrections history. Mobile project: whole check-in in two taps |

## 11. Definition of Done

- [ ] FE-GATE-01 to FE-GATE-12 merged with acceptance criteria ticked.
- [ ] Global DoD in FE/SPEC.md Section 6 met.
- [ ] Check-in and check-out are two taps from the list (verified in the mobile E2E).
- [ ] No client-generated timestamp for check-in or check-out (asserted by tests).
- [ ] Touch targets 44 px or larger on both pages. No horizontal scroll at 360 px.
- [ ] Reviewed by the backend `visits` owner and by a Security desk user in a demo.

## 12. Open items, decisions and assumptions

| # | Item | Note |
|---|---|---|
| D1 | Client-side search | API-CONTRACT.md 3.4 offers `GET /gate/today?q=` (server filters in memory). A phone number in the query string would end up in browser history and server access logs, which conflicts with "no PII in URLs" (FE/SPEC.md Section 4). Decision: load the whole of today's list (a small set) and filter in the browser with `matchesQuery`. The `q` parameter is not used. If the backend later returns only a subset, revisit. Please note this in the contract or move `q` to a POST |
| A1 | `StatusBadge` `overdue` prop | FE/MODULE-INTERFACES.md lists `overdue?: boolean`. Here the server status `pending_checkout` already means Overdue, so the page passes `status` only and the badge must show "Overdue" for `pending_checkout`. Confirm with the SHARED owner |
| A2 | Inside list ordering | Not in the contract. Chosen: Overdue first, then longest inside first, sorted on the client from API values. Confirm with Security |
| 3 | Check-out `remarks` | The contract accepts `remarks?` on `POST /gate/appointments/{id}/check-out` but does not say where it is stored when there is no alert (alert remarks versus visit notes). The UI offers the field and sends it when present. Confirm storage and visibility with the backend `visits` owner, or drop the field |
| 4 | Correction rules | The contract says rules are in the `visits` spec (arrival not after departure, not in the future). The UI mirrors these two as hints only. Also unknown: whether a correction of a completed visit is allowed once the alert has cleared, and any maximum shift. Align with the `visits` spec |
| 5 | Phone on the list | Interviewee phone is shown on each row so that phone search is usable. If InfoSec wants it only in the dialog, move it and keep the matching (search still works on hidden fields) |
| 6 | Autofocus on phones | Tech plan 11.2 asks for the search box focused on load. On phones this opens the keyboard on every load. Implemented as specified. Revisit after UAT |
| 7 | Alert count source | Overdue chip count and the banner use different sources (`gate/today` versus `alerts`). They can differ for a moment between refetches. Acceptable |
| 8 | Contract gap: `Appointment` has no `minutes_inside` outside `/gate/inside` | The check-out dialog on `/gate` computes "Inside for N min" from `visit.actual_arrival_at` and the server clock offset (display only). Alternative: extend `/gate/today` items with `minutes_inside`. Confirm |
