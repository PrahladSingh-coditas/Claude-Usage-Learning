# Admin feature (FE/src/features/admin/)

| Item | Detail |
|---|---|
| Module ID | ADMIN |
| Path | FE/src/features/admin/ |
| Layer | Frontend |
| Roadmap phase | 1 (security users, TA approvals), 2 (settings) |
| Suggested skills | React, TanStack Query, React Hook Form + Zod, table UIs, accessible dialogs |
| Status | Not started |

## 1. Purpose

The TA-only administration screens. There is no Admin or super-user role (BRD Section 3), so TA members administer:

1. **Security users**: create, edit, deactivate, reactivate, reset password (temporary password), unlock.
2. **TA approvals**: approve or reject new TA sign-ups.
3. **Settings**: alert grace, repeat, max repeats, office close time, late tolerance, delivery fallback.

## 2. Traceability

| Reference | How this module meets it |
|---|---|
| BR-17 | TA creates, deactivates and reactivates Security accounts. Security users cannot self-register |
| BR-18 | TA issues a one-time temporary password for Security users who cannot self-serve (no email) |
| BR-16 (amended, tech plan 8.3 and 19.1) | TA approval of verified sign-ups |
| BR-30 and BRD Section 8 | Grace and repeat values are configurable (tech plan 7.6, 19.1 item 2) |
| BR-10 (tolerance) | `late_tolerance_min` setting (BRD open item 13, default 0) |
| Tech plan 8.2, 8.3, 11.1 | Lockout and unlock by TA, temporary passwords, `/admin/*` routes |

## 3. Dependencies

- Needs:
  - AUTH: `useSession()` (role guard is in APP, this module also hides nothing for TA but never renders for Security).
  - API: `api.*`, `ApiError`, `queryKeys.users.security(status)`, `queryKeys.users.taApprovals(status)`, `queryKeys.settings`.
  - SCHEMA: `securityUserSchema`, `settingsSchema`, `applyServerFieldErrors`.
  - SHARED: `PageHeader`, `ConfirmDialog`, `ReasonDialog`, `ISTDateTime`, `EmptyState`, `ErrorState`, `LoadingState`.
  - UI: Table, Dialog, AlertDialog, Tabs, Form, Input, Switch, Toast, DropdownMenu, Badge.
  - APP: route `RequireRole roles={["ta"]}`.
- Used by: APP (routes and nav entries, optional pending-approvals count badge).

Backend: `/users/*` (API-CONTRACT.md 3.2) and `/settings` (3.7).

## 4. Folder contents

```
features/admin/
  SPEC.md
  index.ts                         # AdminPages, usePendingApprovalsCount
  api.ts                           # hooks (below)
  messages.ts                      # strings, error mapping
  components/
    AdminTabs.tsx                  # sub-navigation: Security users | TA approvals | Settings
    SecurityUserTable.tsx
    SecurityUserRowMenu.tsx
    SecurityUserFormDialog.tsx     # create and edit
    TemporaryPasswordDialog.tsx    # one-time reveal + copy
    TaApprovalTable.tsx
    SettingsForm.tsx
    SettingsField.tsx              # label, input, range hint, default hint, error
    DeploymentConfigNote.tsx       # explains recipient numbers are not editable here
  pages/
    SecurityUsersPage.tsx          # /admin/security-users
    TaApprovalsPage.tsx            # /admin/ta-approvals
    SettingsPage.tsx               # /admin/settings
  __tests__/
```

`api.ts` exports: `useSecurityUsers(status)`, `useCreateSecurityUser()`, `useUpdateSecurityUser()`, `useDeactivateSecurityUser()`, `useReactivateSecurityUser()`, `useResetSecurityPassword()`, `useUnlockSecurityUser()`, `useTaApprovals(status)`, `useApproveTa()`, `useRejectTa()`, `usePendingApprovalsCount()`, `useSettings()`, `useUpdateSettings()`.

## 5. Scope

In scope: the three pages above and everything they need.

Out of scope:
- Alert recipient phone numbers and the SMS/WhatsApp provider. These are deployment configuration (BRD Section 8, tech plan 7.6) and have no UI.
- Editing a TA user's details, deactivating TA users (not in the BRD).
- Viewing the audit log screen (the appointment detail shows the per-appointment trail, APPT module).
- A permanent password display. Temporary passwords are shown once.

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| FE-ADMIN-01 | Scaffold, routes, tabs | `index.ts` exports `AdminPages` (`SecurityUsers`, `TaApprovals`, `Settings`). `AdminTabs` links the three pages with `aria-current`. All three routes wrapped in `RequireRole roles={["ta"]}` by APP. Page titles set via `PageHeader` | A Security user opening `/admin/*` sees the Forbidden page. Tabs keyboard navigable | APP routes | S |
| FE-ADMIN-02 | API hooks | Implement every hook in section 4 on top of `api.*` and `queryKeys`. Mutations invalidate `queryKeys.users.security(*)` or `queryKeys.users.taApprovals(*)`. `useUpdateSettings` writes the returned settings into `queryKeys.settings` | Hooks typed from generated types, no `any`. Cache invalidation verified in tests | API | S |
| FE-ADMIN-03 | Security users list `/admin/security-users` | Tabs "Active" and "Inactive" (`GET /users/security?status=`). Columns: full name, username, mobile, email (shows "No email" when empty), status badge, row menu. Desktop is a table. Below 768 px each user is a card with the same actions. Empty state: "No Security users yet. Create the first one." Primary button "Add Security user" | List loads, switches tab without a full reload, shows loading skeleton, empty state, and `ErrorState` with retry | FE-ADMIN-01, 02 | M |
| FE-ADMIN-04 | Create and edit dialog | `SecurityUserFormDialog` with fields full name (required), username (required, unique), mobile (optional), email (optional, shown with the hint "Add an email so this person can reset their own password"). Create calls `POST /users/security`. On `201` open `TemporaryPasswordDialog`. Edit mode (from the row menu) calls `PATCH /users/security/{id}` and does not allow changing the username. `CONFLICT` shows "That username is already used" on the username field. Server `fields` mapped with `applyServerFieldErrors` | Required validation works. Duplicate username shown on the field. Edit never sends `username`. Dialog closes and the list refreshes on success | FE-ADMIN-03, SCHEMA | M |
| FE-ADMIN-05 | Temporary password dialog | `TemporaryPasswordDialog` props: `{ open; username; temporaryPassword; context: "created" \| "reset"; onClose }`. Shows the password in a read-only monospace field with "Copy" (Clipboard API, falls back to select-all and a hint "Press Ctrl+C" when the API is unavailable), a "Show / Hide" toggle (hidden by default), and the text: "This password is shown only once. Give it to {username} in person. They must change it at first login." Cannot be closed by Escape or overlay click. The close button is enabled after the user ticks "I have noted the password" or has copied it. After close the value is removed from component state and React Query cache (the mutation result is read once and reset with `mutation.reset()`) | The password is not present in the DOM after close, not in the URL, not in any cache, not in storage. Copy gives a toast "Copied". Dialog reappears with a new value on each reset | FE-ADMIN-04 | M |
| FE-ADMIN-06 | Row actions with confirmations | `SecurityUserRowMenu` actions by status. Active: Edit, Reset password, Unlock, Deactivate. Inactive: Reactivate. Each uses `ConfirmDialog` with specific wording (section 8.2). Calls `POST /users/security/{id}/deactivate`, `/reactivate`, `/reset-password` (opens `TemporaryPasswordDialog` with context `reset`), `/unlock`. Pending state disables the menu and shows a spinner on the row. Success toasts: "{name} deactivated", "{name} reactivated", "Password reset. Sessions signed out.", "{name} unlocked" | Each action asks for confirmation, calls the right endpoint, updates the row without reload, and shows the toast. Deactivate text warns that the person is signed out immediately | FE-ADMIN-03, 05 | M |
| FE-ADMIN-07 | TA approvals `/admin/ta-approvals` | Tabs "Waiting for approval" (`status=pending_approval`) and "Rejected" (`status=rejected`). Columns: full name, username, company email, mobile, requested at (`ISTDateTime` of `created_at`), actions. "Approve" uses `ConfirmDialog`. "Reject" uses `ReasonDialog` with `required=false`, hint "Reason (optional). Do not enter personal details." Rejected rows are read-only (no re-approve action, not in the contract). Error `FORBIDDEN` shows "You cannot approve your own account" | Approve and reject update the lists. The empty state reads "No sign-ups are waiting." `usePendingApprovalsCount()` returns the count from the first tab's query for use by APP | FE-ADMIN-01, 02 | M |
| FE-ADMIN-08 | Settings page `/admin/settings` | `SettingsForm` loads `GET /settings`. Six fields (section 8.3 table) with label, unit, helper text, range hint, default hint. Validation from `settingsSchema` mirrors the contract ranges. Submit sends only changed keys in `PATCH /settings`. Buttons: Save (disabled when pristine or pending), Reset (restores loaded values). Shows `DeploymentConfigNote`: "SMS and WhatsApp recipient numbers are set at deployment by IT and cannot be changed here." Success toast "Settings saved". Last saved values are the form defaults after success | Out-of-range values blocked client-side with the contract's range in the message. Server `VALIDATION_ERROR` fields land on inputs. Only changed keys are in the request body (tested). Security role cannot open the page | FE-ADMIN-02, SCHEMA | M |
| FE-ADMIN-09 | Tests | See section 10 | All cases pass, folder coverage 80% or more | all above, TEST | M |

## 7. Interfaces

Exports from `index.ts`:

| Export | Meaning |
|---|---|
| `AdminPages` | `{ SecurityUsers, TaApprovals, Settings }` route elements for `routes.tsx` |
| `usePendingApprovalsCount()` | `() => { count: number \| undefined; isLoading: boolean }` for a nav badge in APP |

Endpoints used: `GET/POST /users/security`, `PATCH /users/security/{id}`, `POST /users/security/{id}/(deactivate|reactivate|reset-password|unlock)`, `GET /users/ta-approvals`, `POST /users/ta-approvals/{id}/(approve|reject)`, `GET/PATCH /settings`.

Query keys: `queryKeys.users.security(status)`, `queryKeys.users.taApprovals(status)`, `queryKeys.settings`.

Routes: `/admin/security-users`, `/admin/ta-approvals`, `/admin/settings` (TA only).

## 8. Rules, validation and edge cases

### 8.1 Wireframe: Security users

```
Security users                                    [ + Add Security user ]
[ Active ] [ Inactive ]
+--------------+----------+-------------+----------------+--------+------+
| Name         | Username | Mobile      | Email          | Status | ...  |
+--------------+----------+-------------+----------------+--------+------+
| R. Patil     | gate1    | 98xxxxxx01  | No email       | Active | (:)  |
| S. Khan      | gate2    | 98xxxxxx02  | s.khan@co.com  | Active | (:)  |
+--------------+----------+-------------+----------------+--------+------+
Row menu: Edit | Reset password | Unlock | Deactivate
```

### 8.2 Confirmation wording

| Action | Title | Body | Confirm label |
|---|---|---|---|
| Deactivate | "Deactivate {name}?" | "They are signed out immediately and cannot log in until you reactivate the account." | Deactivate (destructive style) |
| Reactivate | "Reactivate {name}?" | "They can log in again with their existing password." | Reactivate |
| Reset password | "Reset password for {name}?" | "A new temporary password will be created. Their current password stops working and all their sessions are signed out." | Reset password |
| Unlock | "Unlock {name}?" | "Clears the lockout caused by failed login attempts." | Unlock |
| Approve TA | "Approve {name}?" | "They will be able to log in as a TA member and see all interviewee data." | Approve |
| Reject TA | "Reject {name}'s sign-up?" | optional reason | Reject (destructive style) |

### 8.3 Settings fields (ranges from API-CONTRACT.md 3.7)

| Key | Label | Input | Allowed | Helper text |
|---|---|---|---|---|
| `alert_grace_min` | Grace period before alert | number, minutes | 0 to 120 | "Time after the expected departure before the first alert" |
| `alert_repeat_min` | Alert repeat interval | number, minutes | 1 to 120 | "How often the alert repeats until departure is recorded" |
| `alert_max_repeats` | Maximum repeats | number | 1 to 50 | "After this many repeats the alert is marked Unresolved" |
| `office_close_time` | Office closing time (IST) | time `HH:mm` | valid 24 h time | "Alerts stop repeating at or after this time and are marked Unresolved" |
| `late_tolerance_min` | Late tolerance | number, minutes | 0 to 60 | "Arrival after the expected time by up to this many minutes still counts as On time" |
| `delivery_fallback_seconds` | WhatsApp to SMS fallback wait | number, seconds | 10 to 600 | "Wait this long for WhatsApp delivery before sending an SMS" |

Default hints (from tech plan 7.6): 15, 15, 8, 21:00, 0, 45. The last three are placeholders to be confirmed (BRD open items 11 and 13). Integers only. Empty and non-numeric input is invalid.

### 8.4 Other rules

- The temporary password is returned only by `POST /users/security` and `POST /users/security/{id}/reset-password`. The UI never asks for it again.
- A Security user created with `must_change_password` cannot use the system until they change it (AUTH module). The dialog tells TA this.
- Unlock is shown for every active Security user because the `User` object carries no lock information (see 12).
- Pending approvals shown here are only users who already verified their email (status `pending_approval`).
- Success and error toasts never include passwords.
- Each list shows server order and has no client-side sort unless it is by name (A to Z) on the same page.

## 9. Security, privacy and audit

- TA only. The route guard is for UX. The server enforces `require_role("ta")`.
- The temporary password exists only in the mutation result and the dialog state. It is cleared on close and never logged, stored or put into the URL, query cache persistence, or an error report.
- Reason text for rejection carries the hint "Do not enter personal details" because it is copied into the audit data.
- Audit rows (`user.security_created`, `user.updated`, `user.deactivated`, `user.reactivated`, `user.temp_password_issued`, `user.unlocked`, `user.approved`, `user.rejected`, `settings.update`) are written by the backend.

## 10. Testing requirements

| Area | Cases |
|---|---|
| Security users list | Loading, empty, error with retry, tab switch calls the right `status`. Mobile card layout at 360 px |
| Create | Required fields. Duplicate username `CONFLICT` shows field error. Success opens the temporary password dialog and refreshes the list. Edit does not send `username` |
| Temporary password dialog | Hidden by default, toggle works, copy writes to the clipboard mock, fallback hint when clipboard missing, Escape and overlay click do nothing, close disabled until acknowledged, password absent from the DOM and cache afterwards |
| Row actions | Each of the four actions: confirm shown, endpoint called, toast, list updated. Reset opens the password dialog with context `reset`. Inactive user only offers Reactivate |
| TA approvals | Approve, reject with and without reason, rejected tab read-only, `FORBIDDEN` message, empty state, `usePendingApprovalsCount` value |
| Settings | Loads values. Each range boundary (min, max, min minus 1, max plus 1) for all six keys. Only changed keys in the PATCH body. Reset restores. Server field error placement. Security user is blocked from the route (route test) |
| Accessibility | `axe` on the three pages and the two dialogs. Dialog focus trap and return focus to the row menu |
| E2E (TEST module) | TA creates a Security user, copies the password, Security logs in and is forced to change it. TA deactivates and the Security session ends (next call redirects to login). TA approves a new TA signup. TA changes the grace period and it persists after reload |

## 11. Definition of Done

- [ ] FE-ADMIN-01 to FE-ADMIN-09 merged with acceptance criteria ticked.
- [ ] Global DoD in FE/SPEC.md Section 6 met.
- [ ] Temporary password leak checks (DOM, cache, storage, console) pass.
- [ ] Settings ranges identical to API-CONTRACT.md 3.7 (a test reads the ranges from one constant).
- [ ] Reviewed by a backend `users` and `settings` owner for endpoint alignment.

## 12. Open items and assumptions

| # | Item | Note |
|---|---|---|
| 1 | Contract gap: lock state | The `User` object has no `locked_until` or `failed_logins`, so the UI cannot show "Locked". Proposal: add `locked_until: ts \| null` to `User` (TA-visible only). Until then Unlock is available on every active Security user |
| 2 | Contract gap: TA approval list | `GET /users/ta-approvals` returns `User[]`. `created_at` is used as "requested at". No `email_verified_at`. Accepted |
| 3 | Self-approval | The applicant cannot log in while pending, so they never see their own row. The `FORBIDDEN` case is handled only as a defensive message |
| 4 | Rejected sign-ups | No re-open or delete action in the contract. The tab is read-only. Confirm with TA whether they need one |
| 5 | Settings defaults | Default hints 8 repeats, 21:00 closing, 0 tolerance and 45 s fallback are placeholders (tech plan 7.6, BRD open items 11, 13). Update the hint constants when confirmed |
| 6 | Effect on open alerts | Unknown whether changing grace or repeat affects alerts that are already open. The helper text does not promise either. Confirm with the ALERT backend owner and add a sentence |
| 7 | `usePendingApprovalsCount` | Not listed in FE/MODULE-INTERFACES.md 4a. Added here for the APP nav badge. The interfaces file should be extended if APP uses it |
| 8 | Temporary password hand-over | The dialog says "give it in person". The BRD does not specify the channel. Confirm with Security and InfoSec |
