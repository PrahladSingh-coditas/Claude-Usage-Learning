# Auth feature (FE/src/features/auth/)

| Item | Detail |
|---|---|
| Module ID | AUTH |
| Path | FE/src/features/auth/ |
| Layer | Frontend |
| Roadmap phase | 1 |
| Suggested skills | React, React Hook Form + Zod, TanStack Query, accessibility of forms |
| Status | Not started |

## 1. Purpose

All public and credential screens: login, TA sign-up, email verification, forgot and reset password, and change password (including the forced change after a TA-issued temporary password). It also owns the session hook `useSession()` that every other module uses to learn who is logged in, and the logout action.

The screens contain no security logic. The server decides who may log in, what the password policy is, and whether an account is active. The frontend maps the server's error codes to clear, safe messages.

## 2. Traceability

| Reference | How this module meets it |
|---|---|
| BR-01 | Username and password login for TA and Security |
| BR-15 | No interviewee screens. The only public routes are the five listed below |
| BR-16 | TA self-registration with company email, email verification (plus approval, see 12) |
| BR-17 | Security users never see `/signup`. Their accounts come from TA (ADMIN module) |
| BR-18 | Forgot and reset password screens. Forced change after a temporary password |
| Tech plan 8.1 to 8.3, 11.1 | Session cookie and CSRF flow, account lifecycle, public routes |
| BRD 9 (Authentication) | Password reset, email verification at signup |

## 3. Dependencies

- Needs:
  - API module: `api.*`, `ApiError`, `setCsrfToken`, `clearSession`, `queryKeys.me`, generated types.
  - SCHEMA module: `loginSchema`, `signupSchema`, `passwordSchema`, `changePasswordSchema`, `resetPasswordSchema`, `applyServerFieldErrors`.
  - UI and SHARED modules: Form, Input, Button, Alert, Card, `PageHeader`, `ErrorState`.
  - TIME module: `formatIST` (for the lockout time).
  - APP module: router, `RequireAuth`, `PublicOnly`, the `onUnauthenticated` redirect.
- Used by: every module (`useSession`), APP (guards, user menu logout), ADMIN and others (role checks).

Backend: `/auth/*` endpoints in API-CONTRACT.md 3.1.

## 4. Folder contents

```
features/auth/
  SPEC.md
  index.ts                     # public surface: useSession, useLogout, AuthPages (route elements)
  api.ts                       # query and mutation hooks (below)
  messages.ts                  # all user-facing strings + mapAuthError()
  components/
    AuthLayout.tsx             # centred card, product name, no nav, skip link
    PasswordField.tsx          # Input + show/hide toggle + policy hint
    FormErrorSummary.tsx       # role="alert" block for non-field errors
    ResendVerification.tsx     # "Send the verification email again" button
  hooks/
    useSession.ts
    useLogout.ts
    usePostLoginRedirect.ts    # decides target after login / password change
  pages/
    LoginPage.tsx
    SignupPage.tsx
    VerifyEmailPage.tsx
    ForgotPasswordPage.tsx
    ResetPasswordPage.tsx
    ChangePasswordPage.tsx
  __tests__/                   # Vitest + RTL, one file per page and per hook
```

`api.ts` exports: `useMeQuery()`, `useLoginMutation()`, `useLogoutMutation()`, `useSignupMutation()`, `useVerifyEmailMutation()`, `useResendVerificationMutation()`, `useForgotPasswordMutation()`, `useResetPasswordMutation()`, `useChangePasswordMutation()`.

## 5. Scope

In scope:
- The six pages, `useSession`, `useLogout`, error-message mapping, post-login redirect, forced password change flow.
- Neutral, non-enumerating wording on every public screen.

Out of scope:
- Route guards and the app shell (APP). AUTH only exports the hook they use.
- Account creation of Security users, TA approval screens, password reset by TA for Security users (ADMIN).
- Any password strength meter. Strength is judged by the server (`zxcvbn`, common-password list). The client only shows the policy hint and the server's reason.
- Remember-me, social login, MFA (not in the BRD).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| FE-AUTH-01 | Session query and `useSession` | `useMeQuery` calls `GET /auth/me` with key `queryKeys.me`, `retry: false`, `staleTime: 5 min`, `refetchOnWindowFocus: true`. On success call `setCsrfToken(csrf_token)`. `useSession()` returns `{ user, role, csrfToken, isLoading, isAuthenticated }`. A `401 UNAUTHENTICATED` is treated as "not logged in" (`isAuthenticated = false`, no error toast). The CSRF token is only held in the API module's memory | Reload on `/appointments` with a valid cookie restores the session and the CSRF token before any POST. A 401 on `/auth/me` gives `isAuthenticated=false`. Nothing is written to `localStorage` or `sessionStorage` | API module | S |
| FE-AUTH-02 | Error message mapper | `messages.ts` exports `mapAuthError(error: ApiError, ctx): { title?: string; message: string; fieldErrors?: Record<string,string>; action?: "resend-verification" \| "request-reset" }` using the table in section 8. All strings live in `messages.ts` | Every code in the table returns the listed message. Unknown codes return a generic message plus the request ID. Unit tests cover every row | FE-AUTH-01 | S |
| FE-AUTH-03 | Layout and shared bits | `AuthLayout` (card, heading as `h1`, product name, footer note "Internal use only"). `PasswordField` (label, show/hide button with `aria-pressed`, `autocomplete` per use: `current-password` or `new-password`, policy hint "At least 10 characters"). `FormErrorSummary` with `role="alert"` and focus moved to it on submit failure | Axe clean. Show/hide works by keyboard. Screen reader announces form errors | UI, SHARED | S |
| FE-AUTH-04 | Login page `/login` | Fields: username, password (react-hook-form + `loginSchema`). Submit calls `POST /auth/login`, then `setCsrfToken`, seeds `queryKeys.me` cache with the returned user, and navigates via `usePostLoginRedirect`: if `user.must_change_password` go to `/change-password`; else go to `?next=` if it is an internal path (starts with `/`, not `//`) and allowed for the role; else TA to `/appointments`, Security to `/gate`. Shows a notice when `?reason=expired` ("Your session expired. Please log in again.") or `?reset=1` ("Your password was changed. Log in with the new password."). Links to `/signup` and `/forgot-password`. Wrapped in `PublicOnly` (a logged-in user is redirected away). Submit disabled while pending | Wrong credentials show the INVALID_CREDENTIALS message and keep the username, clear the password. Lockout shows the time in IST. `?next=//evil.com` is ignored. Security user with temp password lands on `/change-password`. Enter key submits | FE-AUTH-01 to 03, APP router | M |
| FE-AUTH-05 | Logout | `useLogout()` calls `POST /auth/logout` (ignore errors), then `clearSession()`, `queryClient.clear()`, navigates to `/login`. The user menu in APP uses it | After logout the browser Back button does not show cached protected data (query cache cleared). A failed network call still clears the local state and goes to `/login` | FE-AUTH-01 | S |
| FE-AUTH-06 | Sign-up page `/signup` (TA only) | Fields: full name, username, company email, mobile (optional), password, confirm password (client-only check). Submit `POST /auth/signup`. On `202` replace the form with the confirmation panel (text in section 8). Maps `EMAIL_DOMAIN_NOT_ALLOWED`, `PASSWORD_POLICY`, `CONFLICT`, `VALIDATION_ERROR` (fields shown on the matching inputs). Heading states "Talent Acquisition team sign-up. Security staff accounts are created by TA" so Security staff do not try it | Success panel names the two next steps (verify email, then wait for approval). No navigation to a logged-in area. Field errors from the server appear under the right input. Double submit prevented | FE-AUTH-02, 03, SCHEMA | M |
| FE-AUTH-07 | Verify email page `/verify-email?token=` | Reads `token` from the query string and immediately removes it from the address bar with `history.replaceState`. Calls `POST /auth/verify-email` **exactly once** (guard against React StrictMode double effects with a ref, the token is single-use). States: verifying (spinner), success (status `pending_approval`: "Email verified. A TA team member must approve your account before you can log in."), failure `TOKEN_INVALID` (message plus `ResendVerification` which asks for the email and calls `POST /auth/resend-verification`, always shows the neutral confirmation). Missing token shows the failure state | In dev (StrictMode) the token is submitted once. The token is not visible in the URL after load. Resend always shows "If that address is registered and not yet verified, we sent a new link" | FE-AUTH-02, 03 | S |
| FE-AUTH-08 | Forgot password page `/forgot-password` | Field: email. `POST /auth/forgot-password`. Always show the same confirmation: "If an account exists for that email, we sent a reset link. It is valid for 30 minutes." A note for Security staff: "No email on your account? Ask a TA team member to reset your password." Only `RATE_LIMITED` and network errors show an error | Same screen output for known and unknown emails. 30-minute figure comes from `messages.ts` constant and matches the tech plan 6.1 | FE-AUTH-02, 03 | S |
| FE-AUTH-09 | Reset password page `/reset-password?token=` | Strips the token from the URL like FE-AUTH-07. Fields: new password, confirm. `POST /auth/reset-password {token, new_password}`. Success: navigate to `/login?reset=1`. `TOKEN_INVALID`: message plus link "Request a new link" to `/forgot-password`. `PASSWORD_POLICY`: show `fields.password` under the field | Token not in URL after load. Expired token shows the right state without exposing the form. Success redirects with the notice | FE-AUTH-02, 03 | S |
| FE-AUTH-10 | Change password page `/change-password` | Fields: current, new, confirm. `POST /auth/change-password`. Two modes from `user.must_change_password`: **forced** (banner "You must choose a new password before continuing", no navigation links except Log out) and **voluntary** (reachable from the user menu). On success refetch `queryKeys.me`, then redirect via `usePostLoginRedirect`. Wrong current password shows the server message on the `current_password` field if the API returns one, else INVALID_CREDENTIALS wording | A user with `must_change_password` cannot reach any other screen (APP guard redirects here, and a `403 PASSWORD_CHANGE_REQUIRED` from any API call does the same). After success the flag is false and the user lands on the role home page | FE-AUTH-01, 03, 04 | M |
| FE-AUTH-11 | Tests | See section 10. MSW handlers from the TEST module | All listed cases pass in CI, coverage for the folder 80% or more | all above, TEST | M |

## 7. Interfaces

Exports from `index.ts` (must match FE/MODULE-INTERFACES.md 4a):

| Export | Signature |
|---|---|
| `useSession()` | `() => { user: User \| undefined; role: Role \| undefined; csrfToken: string \| undefined; isLoading: boolean; isAuthenticated: boolean }` |
| `useLogout()` | `() => { logout: () => Promise<void>; isPending: boolean }` |
| `AuthPages` | Route elements: `{ Login, Signup, VerifyEmail, ForgotPassword, ResetPassword, ChangePassword }` used by `routes.tsx` |

Endpoints used: `POST /auth/login`, `POST /auth/logout`, `GET /auth/me`, `POST /auth/signup`, `POST /auth/verify-email`, `POST /auth/resend-verification`, `POST /auth/forgot-password`, `POST /auth/reset-password`, `POST /auth/change-password`.

Query keys: `queryKeys.me`.

Routes: `/login`, `/signup`, `/verify-email`, `/forgot-password`, `/reset-password` (public, wrapped in `PublicOnly` except verify and reset, which work whether or not a session exists), `/change-password` (any authenticated user).

## 8. Rules, validation and error mapping

### 8.1 Wireframes (text)

```
Login                                   Sign-up success
+---------------------------------+     +-----------------------------------+
| Interview & Visitor Management  |     | Check your email                  |
| Log in                          |     | We sent a verification link to    |
| Username  [__________________]  |     | the address you entered.          |
| Password  [____________] (show) |     | 1. Click the link to verify.      |
| [ Log in ]                      |     | 2. A TA team member then approves |
| Forgot password?   TA sign-up   |     |    your account. You can log in   |
+---------------------------------+     |    after that.   [Back to login]  |
                                        +-----------------------------------+
```

### 8.2 Error code to message table (`messages.ts`)

| Code (and context) | Message shown | Extra |
|---|---|---|
| `INVALID_CREDENTIALS` (login) | "The username or password is not correct." | Never says which one |
| `ACCOUNT_LOCKED` (login) | "Too many failed attempts. You can try again at {HH:mm} IST, or ask a TA team member to unlock your account." | `{HH:mm}` from `error.details.locked_until` through `formatIST(..., "time")`. If missing: "in about 15 minutes" |
| `ACCOUNT_NOT_ACTIVE`, `details.status = pending_verification` | "Your email address is not verified yet. Open the link in the email we sent you." | Shows `ResendVerification` |
| `ACCOUNT_NOT_ACTIVE`, `pending_approval` | "Your account is waiting for approval by a TA team member." | |
| `ACCOUNT_NOT_ACTIVE`, `inactive` | "Your account is deactivated. Contact a TA team member." | |
| `ACCOUNT_NOT_ACTIVE`, `rejected` | "Your sign-up request was not approved. Contact a TA team member." | |
| `PASSWORD_POLICY` | The server's `fields.password` text, prefixed "Choose a different password: " | Shown on the password field |
| `TOKEN_INVALID` (verify) | "This verification link is not valid or has expired." | Resend action |
| `TOKEN_INVALID` (reset) | "This reset link is not valid or has expired." | Link to `/forgot-password` |
| `EMAIL_DOMAIN_NOT_ALLOWED` | "Use your company email address to sign up." | Does not list the allowed domains |
| `CONFLICT` (signup) | On `fields.username`: "That username is taken." Otherwise: "We could not create the account with these details. If you already registered, use Forgot password." | See 12 (enumeration trade-off) |
| `RATE_LIMITED` | "Too many attempts. Wait a minute and try again." | Uses the `Retry-After` value if the client exposes it (see 12) |
| `VALIDATION_ERROR` | Field messages from `fields`, via `applyServerFieldErrors` | |
| `NETWORK_ERROR` | "Could not reach the server. Check your connection and try again." | |
| anything else | Server `message` plus "Reference: {requestId}" | |

### 8.3 Other rules

- Public pages never reveal whether a username, email or token exists beyond what the table above states.
- `next` redirect: accept only paths that start with a single `/`, contain no scheme, and match a known route allowed for the role. Otherwise ignore.
- The password input never autocompletes into non-password fields. `autocomplete="username"` on the username field so password managers work.
- All submit buttons are disabled while their mutation is pending.
- Client validation mirrors the server only for obvious cases (required, email format, password length 10 to 128, confirm matches). The server answer wins.
- Focus: on route load focus the first field (login) or the heading (result panels). After a failed submit focus `FormErrorSummary`.

## 9. Security, privacy and audit

- No credentials, tokens or response bodies are logged to the console.
- One-time tokens (verify, reset) are removed from the address bar immediately after reading.
- The CSRF token lives only in memory.
- Cache is cleared on logout so a shared gate PC does not keep the previous user's data.
- The login page does not set or read any cookie itself.
- Audit rows (`auth.login_success`, `auth.login_failure`, `auth.lockout`, `user.signup` and others) are written by the backend. The frontend writes none.

## 10. Testing requirements

Vitest + React Testing Library with MSW:

| Area | Cases |
|---|---|
| `useSession` | 200 gives user and role and calls `setCsrfToken`. 401 gives `isAuthenticated=false`. Nothing stored in web storage |
| Login | Success as TA goes to `/appointments`. Success as Security goes to `/gate`. `must_change_password` goes to `/change-password`. `?next=/appointments/123` honoured for TA. `?next=//evil.com` and `?next=https://x` ignored. Each error row of the mapping table renders its message. Lockout shows IST time. Enter submits. Button disabled while pending. A logged-in user visiting `/login` is redirected |
| Signup | Validation (email format, password length, confirm mismatch). Success shows the two-step panel. `EMAIL_DOMAIN_NOT_ALLOWED`, `PASSWORD_POLICY`, `CONFLICT` (username and generic) render correctly. Server `fields` land on inputs |
| Verify email | Token submitted once under `StrictMode`. Token removed from URL. Success and failure states. Resend shows the neutral message regardless of response |
| Forgot / reset | Same confirmation for 202 always. Reset success redirects to `/login?reset=1`. Invalid token state. Policy error on the field |
| Change password | Forced mode hides navigation. Success refetches `me` and redirects. A `403 PASSWORD_CHANGE_REQUIRED` from a mocked call elsewhere navigates here |
| Logout | Clears query cache and CSRF token, navigates to `/login`, works when the API call fails |
| Accessibility | `axe` on all six pages, labels present, errors announced, focus order |
| E2E (Playwright, TEST module) | TA signup through Mailpit verification link, approval by another TA, login. Security first login with temp password, forced change. Forgot and reset password via Mailpit. Lockout after 5 failures |

## 11. Definition of Done

- [ ] All tasks FE-AUTH-01 to FE-AUTH-11 merged with acceptance criteria ticked.
- [ ] Global DoD in FE/SPEC.md Section 6 met.
- [ ] Every row of the error table has a unit test.
- [ ] No token or password visible in URL, console or storage (checked in E2E).
- [ ] Strings only in `messages.ts`.
- [ ] Reviewed by the backend auth owner for message and status code alignment.

## 12. Open items and assumptions

| # | Item | Note |
|---|---|---|
| 1 | Sign-up approval step | The tech plan (Section 2, 19.1) adds approval by an existing TA, amending BR-16. The signup success text and the `pending_approval` messages assume this is accepted. If reverted to verification-only, change the copy in `messages.ts` only |
| 2 | Contract gap: error `details` | API-CONTRACT.md 1.1 shows `code`, `message`, `fields` only, but several codes rely on `error.details` (`locked_until`, `status`, `request_id`). The envelope definition should add `details`. `ApiError.details` already exists in the interfaces file |
| 3 | Contract gap: `Retry-After` | `RATE_LIMITED` sets a `Retry-After` header, but `ApiError` has no field for it. Proposal: add `retryAfterSeconds?: number` to `ApiError` (API module). Until then the generic wording is used |
| 4 | Enumeration trade-off | `CONFLICT` on signup can reveal that an email is registered. Accepted for usability on an internal tool. InfoSec may prefer a neutral response for the email case. Confirm with the BE auth owner |
| 5 | `ACCOUNT_NOT_ACTIVE` timing | Assumed the backend returns it only after the password was verified, so that account status is not exposed to anyone without the password. Confirm |
| 6 | Password length bound | Client accepts 10 to 128 characters. 128 is an assumption, the contract states only the minimum (10) |
| 7 | Global handling of `PASSWORD_CHANGE_REQUIRED` | AUTH provides the page. The redirect on a 403 with this code must be registered once in APP (`onUnauthenticated` has no equivalent). Raise with the APP owner |
| 8 | Reset link validity wording | "30 minutes" is taken from tech plan 6.1. Keep in sync if the backend changes it |
