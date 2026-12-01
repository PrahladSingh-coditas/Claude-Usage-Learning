# Authentication (BE/app/auth/)

| Item | Detail |
|---|---|
| Module ID | AUTH |
| Path | BE/app/auth/ |
| Layer | Backend |
| Roadmap phase | 1 Auth and users |
| Suggested skills | FastAPI dependencies, server-side sessions, CSRF, Argon2id, zxcvbn, slowapi, email token flows, web security |
| Status | Not started |

## 1. Purpose

AUTH answers "who is calling and may they?" for the whole backend. It owns login and logout, the server-side session, the CSRF token, the password policy and password hashing use, the lockout rules, email verification for TA signup, forgot and reset password, change password, and the FastAPI dependencies (`get_current_user`, `require_role`, `require_csrf`) every router uses. It does **not** own the user table or account administration (USERS).

## 2. Traceability

- BRD: BR-01 (username and password access), BR-15 (no interviewee access), BR-16 (TA signup, email verified before activation), BR-18 (password reset), BR-35 (audit of login and account changes), Section 9 (authentication, authorisation, secure hashed passwords), Section 11 items 4 and 5.
- Tech plan: 8.1 (sessions, CSRF), 8.2 (passwords, lockout), 8.3 (account lifecycle), 8.4 (authorisation matrix), 8.5 (hardening), 9.1 (login audit), 19.5.
- Contract: API-CONTRACT.md 3.1 (all `/auth/*` endpoints), 1.2 (auth error codes), 5 (authorisation summary).

## 3. Dependencies

- Needs: CORE (config, `security` primitives, errors, `independent_session`, hooks, logging, metrics), MIG 0002 (tables), USERS (`users.service` lookups and `register_failed_login`), AUDIT (`record`), NOTIF (`email.send_email` for verification and reset mails), WORKER (cleanup task).
- Used by: every router through `core.deps`, USERS (`auth.service.revoke_all_sessions`), APP (global CSRF dependency).

## 4. Folder contents

```
auth/
  __init__.py
  router.py              # /auth/* endpoints
  schemas.py             # request and response models
  service.py             # login, logout, verify email, reset, change password, revoke_all_sessions, issue_email_verification
  sessions.py            # session create, load, touch, revoke, CSRF derivation
  passwords.py           # validate_password(), common password list loader, PasswordPolicyError
  deps.py                # get_current_user, require_role, require_csrf
  rate_limit.py          # slowapi limiter and key functions
  repository.py          # sessions and token queries
  models.py              # Session, EmailVerificationToken, PasswordResetToken
  tasks.py               # cleanup_task (expired sessions and tokens)
  errors.py              # AccountLocked, AccountNotActive, PasswordChangeRequired, PasswordPolicyError, TokenInvalid, EmailDomainNotAllowed
  data/common_passwords.txt   # offline top-100k list, one per line, lowercase
scripts/tune_argon2.py       # (under BE/scripts) prints timings for parameter sets
```

## 5. Scope

In scope: everything in the folder list, the `sessions`, `email_verification_tokens` and `password_reset_tokens` tables (columns in Section 7), all endpoints in contract 3.1.

Out of scope: the `users` table, TA approval, Security account creation, temporary passwords and unlock (USERS), email templates and sending (NOTIF), the audit writer (AUDIT), Nginx rate limits (DevOps, defence in depth), MFA and SSO (not in this release).

## 6. Task breakdown

| ID | Task | Details | Acceptance criteria | Depends on | Size |
|---|---|---|---|---|---|
| BE-AUTH-01 | Auth settings group | Add `AuthSettings` to CORE config: `SESSION_COOKIE_NAME` (`ivms_session`), `SESSION_ABSOLUTE_HOURS=12`, `SESSION_IDLE_TA_MIN=60`, `SESSION_IDLE_SECURITY_MIN=720`, `SESSION_TOUCH_INTERVAL_SEC=60`, `LOCKOUT_MAX_FAILURES=5`, `LOCKOUT_MINUTES=15`, `EMAIL_VERIFY_TTL_HOURS=24`, `PASSWORD_RESET_TTL_MIN=30`, `PASSWORD_MIN_LENGTH=10`, `PASSWORD_MAX_LENGTH=128`, `PASSWORD_MIN_ZXCVBN_SCORE=3`, `ARGON2_*` (shared with CORE), `RATE_LIMIT_*` strings, `ALLOWED_EMAIL_DOMAINS` (from CORE). All values have defaults from the tech plan and are overridable | Defaults match tech plan 8.1 to 8.3. Invalid values stop startup | BE-CORE-01 | S |
| BE-AUTH-02 | Models and migration 0002 (auth part) | `sessions`: `id` uuid PK, `token_hash` text UNIQUE (SHA-256 hex of the cookie value, so a database leak cannot be replayed), `user_id` FK users, `created_at`, `last_seen_at`, `expires_at` (absolute), `ip` inet, `user_agent` text (truncated to 255), `revoked_at` NULL. Index `(user_id)` and `(expires_at)`. `email_verification_tokens` and `password_reset_tokens`: `id`, `user_id` FK, `token_hash` UNIQUE, `expires_at`, `used_at` NULL, `created_at`. Index `(user_id)`. Grants per MIG matrix. There is **no stored CSRF hash** (see Section 8 and 12). Written together with USERS in the single migration `0002_users_auth` | `alembic upgrade head` creates the tables. MIG review passed. `app_rw` has SELECT, INSERT, UPDATE, DELETE on these three tables | BE-MIG-02, BE-USERS-01 | M |
| BE-AUTH-03 | Password policy | `passwords.py`: `validate_password(plain, *, username, email=None, full_name=None) -> None` raises `PasswordPolicyError` (contract `PASSWORD_POLICY`, `fields.password` holds one human-readable reason). Rules: length 10 to 128, not in the bundled top-100k common list (loaded once into a frozenset, case-insensitive), zxcvbn score at least 3 with `user_inputs=[username, email local part, full name parts]`, must not equal or contain the username. No composition rules (NIST SP 800-63B). Unicode allowed, normalised with NFKC before checks. No outbound breach-list call (restricted egress, tech plan 8.2). Also provide `PasswordPolicyError` messages that never echo the password | `Password123!` rejected (common). `correct horse battery staple` accepted. Password equal to username rejected. 9 characters rejected, 129 rejected. No log line contains the password. Policy check runs under 50 ms | BE-AUTH-01 | M |
| BE-AUTH-04 | Argon2id tuning and rehash | `scripts/tune_argon2.py` runs `hash_password` with several (time, memory, parallelism) sets on the target VM and prints median ms for each, recommending the set closest to 150 ms (accepted band 100 to 250 ms). Record chosen values in `.env.example` and the runbook. `service.login` calls `needs_rehash` after a successful verify and stores a fresh hash when parameters changed | Script runs on the staging VM and the chosen set verifies within the band. A user hashed with old parameters is upgraded transparently on next login (test) | BE-CORE-06 | S |
| BE-AUTH-05 | Session service and CSRF | `sessions.py`: `create_session(db, user, ip, user_agent) -> (raw_token, csrf_token, session)`. `raw_token` is 32 random bytes URL-safe (cookie value), only its SHA-256 is stored. CSRF token = base64url(HMAC-SHA256(CSRF_SECRET, raw_token)), so it can be returned from `/auth/me` on every call **without storing it**, and it dies with the session. `load_session(db, raw_token) -> (Session, User) or None`: looks up by hash, rejects revoked, past `expires_at`, or idle longer than the role limit (TA 60 min, Security 720 min). `touch(db, session)` updates `last_seen_at` at most once per `SESSION_TOUCH_INTERVAL_SEC` to avoid a write per request. `revoke(db, session)`, `revoke_all_for_user(db, user_id, *, except_session_id=None)`. Cookie helper `set_session_cookie(response, raw_token)` with `HttpOnly; Secure; SameSite=Lax; Path=/` (Secure follows `COOKIE_SECURE`, forced true in production) and no `Domain` | Expired, idle, revoked and tampered tokens all fail. Idle limit differs by role. CSRF value is identical across calls for one session and different across sessions. Database dump contains no usable cookie value. Touch writes at most once per interval (assert query count) | BE-AUTH-02, BE-CORE-06 | M |
| BE-AUTH-06 | Dependencies: current user, roles, CSRF | `deps.py`: `get_current_user` reads the cookie, loads the session (BE-AUTH-05), checks `user.status == active` else `ACCOUNT_NOT_ACTIVE` with `details.status`, binds `user_id` to the log context, and enforces `must_change_password`: when set, only `POST /auth/change-password`, `GET /auth/me` and `POST /auth/logout` are allowed, everything else returns `PASSWORD_CHANGE_REQUIRED`. `require_role(*roles)` returns a dependency yielding the user or raising `FORBIDDEN`. `require_csrf`: for unsafe methods, if a session cookie is present compare header `X-CSRF-Token` with the derived token using constant-time comparison, else `CSRF_FAILED`; for safe methods or no cookie do nothing (the endpoint's own auth dependency then returns `UNAUTHENTICATED`). Expose `Actor` for AUDIT from the loaded user. Re-exported by `core.deps` | RBAC matrix test (TEST module) passes for every route. Cookie present with a bad token gives `CSRF_FAILED`, with no header gives `CSRF_FAILED`. User flagged `must_change_password` is blocked from `/appointments` and allowed on the three paths. Deactivated user with an old cookie gets `UNAUTHENTICATED` (session revoked) | BE-AUTH-05, BE-CORE-12 | M |
| BE-AUTH-07 | Login, logout, me | `POST /auth/login`: (1) normalise username (case-insensitive, `citext`), (2) load user, (3) **if locked** (`locked_until > now()`) return `ACCOUNT_LOCKED` with `details.locked_until` without verifying the password, (4) verify the password; if the user does not exist run `dummy_verify()` so timing matches, (5) on failure: increment the counter **inside `independent_session()`** so it persists even though the request fails, write `auth.login_failure`, at 5 consecutive failures set `locked_until = now() + 15 min` and write `auth.lockout`, return `INVALID_CREDENTIALS` (same message for unknown user and wrong password), (6) on success check status (`ACCOUNT_NOT_ACTIVE` with `details.status` only after the password was correct), reset the failure counter, rehash if needed, create a **new** session (never reuse an id from an existing cookie, prevents fixation), set the cookie, write `auth.login_success`, return `{ user, csrf_token }`. `POST /auth/logout` revokes the session, clears the cookie, writes `auth.logout`, returns 204. `GET /auth/me` returns `{ user, csrf_token }`. Failure and lockout metrics `login_failures_total`, `account_lockouts_total` | Test cases: correct login; wrong password x5 then correct password still `ACCOUNT_LOCKED`; lock expires after 15 min (frozen clock); unknown user returns the same body and similar timing as wrong password (within a tolerance in a statistical test); pending and inactive accounts get `ACCOUNT_NOT_ACTIVE` only with the right password; session id changes at login; logout invalidates the cookie; counter persists after the failed request; audit rows exist for each case | BE-AUTH-06, BE-USERS-09, BE-AUDIT-04 | L |
| BE-AUTH-08 | Rate limiting | `rate_limit.py` with slowapi and Redis storage (`REDIS_URL`). Client key is the IP after APP trusted-proxy handling. Limits: `/auth/login` 10 per minute per IP and 20 per hour per username (key on the lower-cased username hash, never the raw value, to avoid user-controlled key growth and PII in Redis), `/auth/signup` 5 per hour per IP, `/auth/forgot-password` and `/auth/resend-verification` 5 per hour per IP and 3 per hour per email hash, `/auth/reset-password` and `/auth/verify-email` 10 per hour per IP. Exceeding returns `RATE_LIMITED` with `Retry-After`. Counters use hashed identifiers only. These are a second layer behind the Nginx `limit_req` (tech plan 12.3) | Burst test hits the limits and gets 429 with the header. A limited username does not lock the account (limits and lockout are independent). Redis keys contain no raw username, email or IP-derived PII beyond the IP itself (IPs are acceptable, see 12) | BE-AUTH-07 | S |
| BE-AUTH-09 | Email verification | `service.issue_email_verification(db, user)`: invalidate older unused tokens for the user, create a token (`generate_token`), store the hash with TTL 24 h, send mail template `verify_email` through `notifications.email.send_email` with a link `BASE_URL/verify-email?token=...` (the raw token only appears in the email). `POST /auth/signup` (the endpoint lives here; the record creation is `users.service.create_ta_signup`): validates domain (`EMAIL_DOMAIN_NOT_ALLOWED`), password policy, uniqueness (`CONFLICT`), creates the TA in `pending_verification`, issues the token, audit `user.signup`, returns 202. `POST /auth/verify-email {token}`: marks the token used (single-use, row lock), calls `users.service.mark_email_verified` (status `pending_approval`), audit `user.email_verified`, sends `ta_approval_request` to all active TA approvers (`users.service.list_ta_approvers_emails`), returns `{ status: "pending_approval" }`. `POST /auth/resend-verification {email}` always returns 202 and only acts when a `pending_verification` user exists | Token cannot be used twice or after 24 h or after a newer token was issued (`TOKEN_INVALID`). Email contains a link and no password. Resend for an unknown email returns 202 and sends nothing. Signup with a non-listed domain returns `EMAIL_DOMAIN_NOT_ALLOWED`. Two concurrent verify calls: one succeeds, one `TOKEN_INVALID` | BE-AUTH-05, BE-USERS-03, BE-USERS-04, NOTIF `email.send_email` (can be stubbed until NOTIF ships) | M |
| BE-AUTH-10 | Forgot and reset password | `POST /auth/forgot-password {email}`: always 202 with the same body. If an **active** user with that email exists: invalidate older reset tokens, create a token (TTL 30 min), enqueue the `reset_password` email (the work is enqueued, so response time does not depend on whether the user exists), audit `auth.password_reset_requested` (entity is the user id). `POST /auth/reset-password {token, new_password}`: validate token (single-use, not expired), validate the password policy, set the new hash, clear `failed_logins`, `locked_until` and `must_change_password`, **revoke all sessions**, mark the token used, audit `auth.password_reset_completed`, return 204. Security users without email cannot use this flow and are reset by a TA (USERS) | Unknown email, inactive user and active user produce identical responses. Used, expired and unknown tokens give `TOKEN_INVALID`. Weak password gives `PASSWORD_POLICY` and the token stays valid. After reset all old sessions fail. Lockout is cleared | BE-AUTH-09, BE-AUTH-03 | M |
| BE-AUTH-11 | Change password | `POST /auth/change-password {current_password, new_password}` (authenticated, allowed while `must_change_password`). Verify the current password (a wrong value counts toward the lockout counter like a failed login), validate the new one (policy, must differ from the current), store hash, clear `must_change_password`, revoke every session except the current one, audit `auth.password_changed`, return 204 | Wrong current password returns `INVALID_CREDENTIALS`. A user created with a temporary password (USERS) can change it and then use the app. Other sessions of the user are logged out | BE-AUTH-06, BE-AUTH-03 | S |
| BE-AUTH-12 | Revocation helper and cleanup task | `service.revoke_all_sessions(db, user_id)` (used by USERS on deactivate and password reset). Celery task `auth.cleanup_task` (daily 04:00 IST, queue `default`) deletes sessions expired or revoked more than 7 days ago and tokens expired or used more than 7 days ago; logs counts only | Deactivating a user revokes all sessions in the same transaction (integration test with USERS). Cleanup removes only old rows | BE-AUTH-05, BE-WORKER-02 | S |
| BE-AUTH-13 | Security hardening tests | Dedicated test module: cookie flags on login response (`HttpOnly`, `Secure`, `SameSite=Lax`, `Path=/`, no `Domain`), session fixation (pre-set cookie is ignored), CSRF matrix over every unsafe route, account enumeration (login, signup message differences are limited to the documented `CONFLICT`, forgot and resend identical), timing comparison for unknown user, brute-force lockout, password never logged (scan captured logs), `Cache-Control: no-store` on auth responses, logout from one device keeps other sessions, role escalation attempt by editing the cookie fails | All cases automated in CI. Bandit clean on the module | BE-AUTH-07, BE-AUTH-10, BE-AUTH-11 | M |

## 7. Interfaces

**Endpoints** (exactly as API-CONTRACT.md 3.1): `POST /auth/login`, `POST /auth/logout`, `GET /auth/me`, `POST /auth/signup`, `POST /auth/verify-email`, `POST /auth/resend-verification`, `POST /auth/forgot-password`, `POST /auth/reset-password`, `POST /auth/change-password`.

**Python (from BE/MODULE-INTERFACES.md):** `deps.get_current_user`, `deps.require_role`, `deps.require_csrf`, `service.revoke_all_sessions(db, user_id)`, `service.issue_email_verification(db, user)`, `service.validate_password(plain, *, username, email)`.

**Tables owned**

| Table | Columns |
|---|---|
| `sessions` | `id`, `token_hash` UNIQUE, `user_id`, `created_at`, `last_seen_at`, `expires_at`, `ip`, `user_agent`, `revoked_at` |
| `email_verification_tokens` | `id`, `user_id`, `token_hash` UNIQUE, `expires_at`, `used_at`, `created_at` |
| `password_reset_tokens` | same columns |

**Cookie**: `ivms_session`, `HttpOnly; Secure; SameSite=Lax; Path=/`. **Header**: `X-CSRF-Token` on unsafe methods. **Task**: `auth.cleanup_task`.

## 8. Rules, validation and edge cases

- **Session lifetime**: TA idle 60 min, absolute 12 h. Security absolute 12 h (one shift) and idle 12 h so the gate-desk alert screen is not logged out (tech plan 8.1). Values are config.
- **Lockout**: 5 consecutive failures lock the account for 15 minutes, counted per username on the user row. TA can unlock Security accounts (USERS). A successful login resets the counter. Unknown usernames are limited only by IP rate limits because there is no row to count on.
- **Failure writes survive errors**: the failed-login counter and its audit row use `independent_session()` because the request itself ends in an error and the normal transaction rolls back.
- **CSRF derivation**: `HMAC(CSRF_SECRET, raw cookie value)`. Rotating `CSRF_SECRET` invalidates all CSRF tokens, so clients refetch `/auth/me` (the frontend already does this after a `CSRF_FAILED`).
- **No enumeration**: `INVALID_CREDENTIALS` for unknown user and wrong password. Forgot and resend always return 202. Documented exceptions: signup returns `CONFLICT` for a taken username or email (contract 3.1), and a locked account returns `ACCOUNT_LOCKED` (reveals the username exists, accepted).
- **Status check order**: credentials first, status second. A wrong password never reveals the status.
- **Tokens**: random 256-bit, only hashes stored, single-use, short-lived, issuing a new token invalidates earlier ones. Raw tokens appear only in the email link.
- **Deactivated user**: all sessions revoked in the same transaction as the status change. A leftover cookie is rejected on the next request.
- **Time**: all comparisons use the database clock (`now()`) or the injected `Clock`, never client time.
- **Content type**: login and all auth bodies are JSON only.

## 9. Security, privacy and audit

- Argon2id with parameters tuned to 100 to 250 ms. Passwords and tokens are never logged, never audited and never placed in URLs except the one-time email link tokens (`/verify-email?token=...` and `/reset-password?token=...`). The frontend removes the token from the address bar after reading it (FE AUTH spec).
- Cookie flags as above. Same origin, no CORS.
- Roles allowed: public for signup, verify, resend, forgot, reset and login; any authenticated user for logout, me and change-password.
- Audit actions written: `auth.login_success`, `auth.login_failure`, `auth.lockout`, `auth.logout`, `auth.password_reset_requested`, `auth.password_reset_completed`, `auth.password_changed`, `user.signup`, `user.email_verified`. Audit `data` holds only non-PII facts such as `{"reason": "bad_password"}` or `{"remaining": 3}`. The username typed at a failed login is **not** stored (it may be an email or a mistyped secret).
- Email addresses are personal data: only sent to the mail relay, never logged (log masking as backup).

## 10. Testing requirements

- Unit: password policy cases (length, common list, zxcvbn with user inputs, NFKC, equal to username), CSRF derivation, session expiry maths with a frozen clock (absolute, idle per role), token single-use, cookie flags.
- Integration (testcontainers): every endpoint happy path and each error code in the contract for this module, lockout across the 15-minute boundary, sessions revoked on password reset and on deactivate, cleanup task, rate limit responses, concurrent verify-email, `independent_session` persistence on failed login.
- RBAC matrix (TEST module): every route in the app is called with no session, TA and Security, and `must_change_password` users, expecting the contract status.
- Security tests as in BE-AUTH-13, plus an OWASP ZAP baseline run in Phase 6.
- Timing test with a tolerance for unknown versus known user (marked non-flaky by comparing medians over 200 requests).

## 11. Definition of Done

- [ ] All items in the Global Definition of Done in BE/SPEC.md Section 7.
- [ ] Every `/auth/*` endpoint matches API-CONTRACT.md 3.1 and the error codes in 1.2.
- [ ] Sessions store only hashes, CSRF is derived, cookie flags verified.
- [ ] Lockout, no-enumeration and fixation tests pass.
- [ ] Password policy meets tech plan 8.2 and the common password list is bundled offline.
- [ ] Failed-login counter and audit persist when the request fails.
- [ ] Argon2 parameters tuned on the target VM and recorded.

## 12. Open items and assumptions

- **Tech plan conflict (needs a decision):** tech plan 6.1 lists `csrf_token_hash` on `sessions` and 8.1 says the CSRF token is "returned from `/auth/me`". A hash cannot be returned later. This spec derives the token with an HMAC instead and stores nothing. If the team prefers storing it, add the column and keep the same behaviour.
- **Contract gap:** the signup response and the verify-email flow need the approval notification (`ta_approval_request`), which is new in tech plan 8.3 and amends BR-16 (tech plan 19.1 item 1). Confirm the BRD amendment before UAT.
- **Interface gap:** `auth.cleanup_task` must be added to the task registry in BE/MODULE-INTERFACES.md Section 4 (daily 04:00 IST).
- **Interface gap:** `core.db.independent_session()` is required by BE-AUTH-07 and is not in the interfaces file (see CORE 12).
- Assumption: Security idle timeout 720 minutes and TA 60 minutes (tech plan 8.1, confirm in 19.5 item 1). Lockout 5 failures and 15 minutes.
- Assumption: zxcvbn minimum score 3. Tune with InfoSec (BRD open item 5).
- Assumption: IP addresses stored on sessions and in rate-limit keys are acceptable operational data. Confirm with Legal under the DPDP review (BRD open item 7).
- Open (BRD open item 4): the allow-listed email domains are config (`ALLOWED_EMAIL_DOMAINS`) and must be supplied before staging.
- Open (tech plan 19.5 item 2): password reset for Security users without email is the TA-issued temporary password (USERS). They have no self-service reset.
