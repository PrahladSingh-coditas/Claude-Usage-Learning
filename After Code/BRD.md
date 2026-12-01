# Business Requirement Document (BRD)

## Interview Scheduling and Visitor Management System

---

## 1. Document Control

| Item | Detail |
|---|---|
| Document title | BRD – Interview Scheduling and Visitor Management System |
| Version | 1.0 (Draft) |
| Date | 2026-12-01 |
| Status | Draft – pending review and sign-off |
| Business owners | Talent Acquisition (TA) Team, Security Team |
| Prepared by | _To be filled_ |
| Reviewers / approvers | See Section 14 (Sign-off) |

**Revision history**

| Version | Date | Description |
|---|---|---|
| 1.0 | 2026-12-01 | Initial draft, incorporating clarifications gathered from stakeholders |

---

## 2. Business Overview

### 2.1 Purpose
Build an internal office web application to manage interview appointments and track interviewees' entry into and exit from the office premises.

The application is a single shared interface for two internal teams:

1. **Talent Acquisition (TA) Team** – schedules and manages interview appointments.
2. **Security Team** – verifies interviewees on arrival, records arrival and departure, and responds to missed-checkout alerts.

**Interviewees never access the application.** Their details are entered by TA, and their movements are recorded by Security.

### 2.2 Business Objectives

- Centralise interview appointment management.
- Improve coordination between the TA and Security teams.
- Track interviewee arrivals and departures accurately.
- Make delayed arrivals visible.
- Automatically identify interviewees who have not checked out on time.
- Alert Security promptly so that no departure goes untracked.
- Improve visitor management, office security and accountability.

### 2.3 Scope

**In scope**

- TA sign-up, login, and management of TA and Security user accounts.
- Creating, editing, rescheduling and cancelling interview appointments.
- Capturing interviewer and interviewee details (Aadhaar: last 4 digits only).
- Auto-calculation of expected departure time.
- Security view of scheduled appointments, with search and a "currently inside office" list.
- Recording actual arrival and departure; arrival delay identification.
- Correction of wrongly recorded actual times with an audit trail.
- Missed-checkout monitoring and alerts (in-app and SMS/WhatsApp), with acknowledgement and remarks.
- TA read-only visibility of arrival, departure and delay status.
- Daily visitor log (view/print) and CSV/Excel export.
- Audit logging and a 1-year data-retention policy.
- Responsive web application (desktop, tablet and phone browsers), single office, IST time zone.

**Out of scope (for this release)**

- Any interviewee login or interviewee-facing interface (permanent rule, see BR-15).
- Walk-in / unscheduled visitor registration.
- Alerts for no-shows (interviewees who never arrive).
- Multiple interviewers or back-to-back interview rounds in a single appointment.
- Multiple offices / time zones.
- Integration with an HR employee directory (interviewer details are typed in).
- Storing the full Aadhaar number or a scan/image of the Aadhaar card.
- A Super-Admin role.
- A native mobile application.
- Visitor badge printing and companion/vehicle tracking.

---

## 3. Stakeholders and User Roles

| Role | Description | Access |
|---|---|---|
| **TA Team member** | Creates and manages interview appointments; manages Security user accounts. | Login required. Self-registers (see BR-16). |
| **Security Team member** | Verifies visitors, records arrival and departure, responds to alerts. | Login required. Account is created by a TA user. |
| **Interviewee** | Candidate attending the interview. | **No access.** Managed by TA, tracked by Security. |
| **Interviewer** | Employee conducting the interview. | **No access.** Recorded only as data on the appointment. |

There is no separate Admin or super-user role. TA members perform user administration for Security accounts.

---

## 4. Business Workflow

### 4.1 Account Setup

1. A TA member signs up with a company email address; the system verifies the email before the account becomes active.
2. Once logged in, a TA member can create (and deactivate) Security user accounts.
3. All users log in with a username and password.

### 4.2 Interview Scheduling – TA Team

A TA member logs in and creates an appointment with the following information.

**A. Interviewer details**

- Interviewer name (mandatory)
- Employee ID (mandatory)
- Department, email, phone (optional)

**B. Interviewee details**

- Full name (mandatory)
- Contact number (mandatory)
- Email address (mandatory)
- Position / role applied for (mandatory)
- Aadhaar – last 4 digits only (mandatory)

**C. Appointment details**

- Interview date (mandatory)
- Interview time (mandatory)
- Expected arrival date and time (mandatory)
- Expected interview duration (mandatory)
- **Expected departure time – calculated automatically** as *interview time + duration*. It cannot be edited directly; it changes only when the interview time or duration changes.

After the appointment is saved, it is immediately visible to the Security team.

Each appointment has exactly one interviewer and one interviewee. If an interviewee has multiple rounds, TA creates a separate appointment for each.

### 4.3 Interviewee Arrival – Security Team

1. Security opens today's appointment list and finds the interviewee (search by name or phone number).
2. Security verifies the interviewee's details against the appointment, including the Aadhaar last 4 digits against the physical card.
3. Security records the actual arrival time (check-in). Check-in is allowed only on the appointment date; early arrival on the same day is allowed.
4. The system compares actual and expected arrival and displays **On time**, **Late by X min**, or **Early by X min**.

### 4.4 Interviewee Departure – Security Team

1. When the interviewee leaves, Security records the actual departure time (check-out).
2. The system stores the timestamp against the appointment and shows how it compares with the expected departure.
3. The visit is **complete only after the departure is recorded**.

### 4.5 Checkout Monitoring and Alerts

1. The system continuously monitors every checked-in interviewee who has not checked out.
2. When the current time passes *expected departure + grace period* (default 15 minutes), the system raises an alert.
3. The alert appears in-app on the Security screen and is sent by SMS/WhatsApp to the configured Security desk/lead number(s).
4. The alert repeats at a fixed interval (default 15 minutes) until the departure is recorded.
5. Security responds **physically** – they locate the interviewee in the office and escort them out.
6. In the application, Security can **acknowledge** the alert (user and time are logged), add **remarks** (e.g. "found in cafeteria, escorted out"), and record the **actual departure time**.
7. Recording the departure clears the alert and completes the visit.

### 4.6 Appointment Status Lifecycle

| Status | Meaning | Next states |
|---|---|---|
| Scheduled | Created by TA; interviewee not yet arrived. | Checked-in, Cancelled |
| Checked-in | Arrival recorded by Security. | Checked-out (Completed), Pending Checkout |
| Pending Checkout | Checked in, expected departure + grace has passed, no departure recorded. Alert active. | Checked-out (Completed) |
| Checked-out (Completed) | Departure recorded; visit complete. | – |
| Cancelled | Cancelled by TA with a reason (only before check-in). | – |

---

## 5. Business Requirements

### 5.1 Access and User Management

| ID | Requirement | Responsible |
|---|---|---|
| BR-01 | The application must support access for the TA and Security teams, authenticated by username and password. | TA / Security |
| BR-15 | Interviewees must not have access to or interact with the application. | Business rule |
| BR-16 | TA members must be able to self-register using a company email domain; the email must be verified before the account is activated. | TA |
| BR-17 | A TA member must be able to create, deactivate and reactivate Security user accounts. Security users cannot self-register. | TA |
| BR-18 | The system must allow users to reset a forgotten password. | TA / Security |

### 5.2 Appointment Management (TA)

| ID | Requirement | Responsible |
|---|---|---|
| BR-02 | The TA team must be able to create interview appointments. | TA |
| BR-03 | The TA team must be able to enter interviewer details: name and employee ID (mandatory); department, email and phone (optional). | TA |
| BR-04 | The TA team must be able to enter interviewee details: full name, contact number, email, position applied for and Aadhaar last 4 digits. | TA |
| BR-05 | The TA team must be able to define the interview date, interview time and expected arrival time. | TA |
| BR-06 | The TA team must be able to specify the expected interview duration. The system must calculate the expected departure time as *interview time + duration*; it must not be directly editable. | TA / System |
| BR-19 | The TA team must be able to edit an appointment before check-in. | TA |
| BR-20 | The TA team must be able to reschedule an appointment; the system must keep a history of the previous schedule. | TA |
| BR-21 | The TA team must be able to cancel an appointment before check-in, with a mandatory reason. Cancelled appointments are removed from Security's active list but remain in history. | TA |
| BR-22 | After check-in, appointment fields must be locked. The only permitted TA change is extending the interview duration, which recalculates the expected departure time and the alert time. | TA / System |
| BR-23 | All TA users must be able to view and manage all appointments (shared team workspace). | TA |
| BR-24 | TA must be able to view, read-only, the check-in status, actual arrival, actual departure and delay for appointments. | TA |

### 5.3 Arrival and Departure (Security)

| ID | Requirement | Responsible |
|---|---|---|
| BR-07 | Scheduled appointments must be accessible to the Security team as soon as they are created. | Security |
| BR-25 | Security must see today's appointments with their status and be able to search by interviewee name or phone number. | Security |
| BR-08 | Security must be able to verify interviewee details on arrival, including the Aadhaar last 4 digits. | Security |
| BR-09 | Security must be able to record the actual arrival time. Check-in is permitted only on the appointment date (early same-day arrival allowed). | Security |
| BR-10 | The system must identify arrival delay by comparing actual and expected arrival time, showing On time, Late by X min or Early by X min. | System |
| BR-11 | Security must be able to record the actual departure time. | Security |
| BR-26 | The system must show the actual departure compared with the expected departure (on time / late / early by X min). | System |
| BR-27 | Security must have a live list of interviewees currently inside the office (checked in, not yet checked out). | Security |
| BR-28 | Security must be able to correct a wrongly recorded actual arrival or departure time. A reason is mandatory and the original and corrected values must be kept in the audit trail. | Security |
| BR-29 | A visit must be marked complete only after the actual departure is recorded. | System |

### 5.4 Checkout Monitoring and Alerts

| ID | Requirement | Responsible |
|---|---|---|
| BR-12 | The system must monitor checked-in interviewees who have not checked out by their expected departure time. | System |
| BR-13 | The system must alert the Security team when an interviewee has not checked out within *expected departure + grace period*. Alerts are shown in-app and sent by SMS/WhatsApp to fixed Security desk/lead number(s). | System |
| BR-30 | The alert must repeat at a configured interval until the departure is recorded. Defaults: grace 15 min, repeat every 15 min. | System |
| BR-14 | Security must be able to investigate and act on pending checkouts. Physical follow-up (locate and escort out) happens outside the app. In the app, Security can acknowledge the alert, add remarks and record the actual departure time. | Security |
| BR-31 | Acknowledging an alert must log the user and the time. Recording the departure must clear the alert. | System |
| BR-32 | No alert is generated for interviewees who never checked in (no-shows). | System |

### 5.5 Reporting, Audit and Data

| ID | Requirement | Responsible |
|---|---|---|
| BR-33 | The system must provide a daily visitor log (view and print) showing interviewee, interviewer, expected/actual arrival, delay, expected/actual departure, and status. | TA / Security |
| BR-34 | The system must allow export of visit data to CSV/Excel for a selected date range. | TA / Security |
| BR-35 | Every create, edit, reschedule, cancel, check-in, check-out, time correction, acknowledgement and account change must be recorded in an audit log with user and timestamp. | System |
| BR-36 | Interviewee personal data must be retained for 1 year and then permanently purged. | System |

---

## 6. Data Requirements

### 6.1 User

| Field | Notes |
|---|---|
| Full name | Mandatory |
| Username | Mandatory, unique |
| Company email | Mandatory for TA; verified at signup |
| Password | Stored securely (hashed) |
| Role | TA or Security |
| Mobile number | Optional |
| Status | Active / Inactive |

### 6.2 Appointment

| Field | Mandatory | Notes |
|---|---|---|
| Interviewer name | Yes | Free text |
| Interviewer employee ID | Yes | Free text |
| Interviewer department / email / phone | No | |
| Interviewee full name | Yes | |
| Interviewee contact number | Yes | |
| Interviewee email | Yes | |
| Position applied for | Yes | |
| Aadhaar last 4 digits | Yes | Shown masked (XXXX-XXXX-1234); full number never stored |
| Interview date | Yes | |
| Interview time | Yes | |
| Expected arrival date and time | Yes | |
| Expected duration | Yes | |
| Expected departure time | Auto | Interview time + duration |
| Status | Auto | See Section 4.6 |
| Created by / created at | Auto | |
| Cancellation reason | If cancelled | |

### 6.3 Visit record

| Field | Notes |
|---|---|
| Actual arrival time | Recorded by Security; includes who recorded it |
| Arrival delay | Auto: On time / Late / Early, in minutes |
| Actual departure time | Recorded by Security; includes who recorded it |
| Departure variance | Auto: compared with expected departure |
| Time-correction history | Old value, new value, reason, user, timestamp |

### 6.4 Alert

| Field | Notes |
|---|---|
| Appointment reference | |
| Alert raised at / repeat count | |
| Channels sent | In-app, SMS/WhatsApp, with delivery status |
| Acknowledged by / at | |
| Remarks | Free text |
| Cleared at | When departure was recorded |

---

## 7. Business Rules and Constraints

1. Only the TA and Security teams are authorised to use the application.
2. Interviewees have no direct access to the application.
3. Appointments are created and managed by the TA team; all TA users can manage all appointments.
4. Every appointment has exactly one interviewer and one interviewee.
5. TA defines the interview time, expected arrival and duration.
6. Expected departure = interview time + duration, calculated automatically and not directly editable.
7. Security records actual arrival and departure times.
8. Arrival delay is derived by comparing expected and actual arrival times (Late if actual is after expected).
9. Check-in is allowed only on the appointment date; no walk-ins.
10. A visit is complete only after the departure is recorded.
11. After check-in, appointment fields are locked except for extending the duration.
12. If an interviewee has not checked out by expected departure + grace period, Security must receive an alert.
13. Only the last 4 digits of Aadhaar may be stored or displayed.
14. Security accounts are created only by TA users.
15. Data older than 1 year is purged.

---

## 8. Alert Rules

| Aspect | Rule |
|---|---|
| Applies to | Appointments with status Checked-in and no actual departure |
| Trigger time | Expected departure time + grace period (default 15 min, configurable) |
| Repeat | Every 15 min (configurable) until departure is recorded |
| Channels | In-app alert/banner on the Security screen; SMS/WhatsApp message |
| Recipients (SMS/WhatsApp) | Fixed Security desk/lead number(s) set at deployment |
| Message content | Interviewee name, phone number, interviewer name, expected departure time, minutes overdue |
| Security actions | Acknowledge, add remarks, record actual departure |
| Clears when | Actual departure is recorded |
| Duration extended by TA | Expected departure and alert time are recalculated |
| Not applicable to | No-shows, cancelled appointments, completed visits |

---

## 9. Non-Functional and Compliance Requirements

| Area | Requirement |
|---|---|
| Platform | Responsive web application usable on desktop, tablet and phone browsers |
| Time zone | Single office; all times in IST |
| Authentication | Username/password; email verification at TA signup; password reset; secure hashed password storage |
| Authorisation | Role-based: TA and Security see only the functions defined for their role |
| Privacy | Only Aadhaar last 4 digits stored; masked display; handling must comply with the DPDP Act, 2023 and Aadhaar-related regulations |
| Data protection | Encryption in transit (HTTPS) and at rest for personal data |
| Retention | 1 year, then permanent purge |
| Audit | Immutable audit log of significant actions (BR-35) |
| Alert reliability | Alerts must fire within 1 minute of the trigger time (target); failed SMS/WhatsApp sends must be logged and visible |
| Availability | Available during office hours at minimum (target to be confirmed) |
| Usability | The Security check-in/check-out flow should be completable in few steps, suitable for a busy gate desk |

---

## 10. Assumptions

1. The organisation has a single office location and a single time zone (IST).
2. The company email domain used for TA signup is known and will be configured.
3. Default alert grace period (15 min) and repeat interval (15 min) are acceptable and will be configurable.
4. Security desk/lead mobile number(s) for alerts are provided by the Security team.
5. Security staff have access to a PC, tablet or phone at the gate/desk.
6. Interviewees carry their physical Aadhaar card for verification.
7. An SMS/WhatsApp provider will be procured and onboarded by the organisation.
8. Interviews can be rescheduled or cancelled only before check-in.

---

## 11. Open Items and Risks

| # | Item | Owner | Impact |
|---|---|---|---|
| 1 | Choose SMS vs WhatsApp and the provider (e.g. Twilio, MSG91, Gupshup, WhatsApp Business API); WhatsApp needs pre-approved message templates. | TA / IT | Alert delivery |
| 2 | Confirm alert grace period and repeat interval values. | Security | Alert tuning |
| 3 | Provide the fixed Security desk/lead number(s) for SMS/WhatsApp. | Security | Alert delivery |
| 4 | Confirm the company email domain(s) permitted for TA signup. | TA / IT | Access control |
| 5 | Define password policy (length, complexity, expiry) and the reset method. | IT / InfoSec | Security |
| 6 | Self-signup lets any employee with a company email become TA and see interviewee data; confirm this is acceptable or add an approval step. | TA / InfoSec | Data privacy |
| 7 | Legal / InfoSec sign-off on storing phone, email and Aadhaar last 4, and on the 1-year retention. | Legal / InfoSec | Compliance |
| 8 | Employee ID is free text with no validation against HR records; risk of typos. | TA | Data quality |
| 9 | Define behaviour when an interviewee leaves earlier than expected (allowed; departure simply recorded). Confirm no early-departure flag is needed. | TA / Security | Process |
| 10 | Define handling if an interviewee checks in but the interview is rescheduled/cancelled by TA on the same day (cancel is blocked after check-in). | TA / Security | Process |
| 11 | Define handling of interviewees who never check out and the alert stays active past office closing time (overnight). | Security | Process |
| 12 | Reporting depth beyond the daily log and CSV/Excel export (e.g. delay or overstay summaries) is not in this release. | TA / Security | Future scope |
| 13 | Define when the "Late" label should apply, if a tolerance (e.g. 10 min) is wanted. Currently any time after expected arrival is Late. | TA / Security | Process |

---

## 12. Expected Business Outcomes and Success Measures

| Outcome | Measure |
|---|---|
| Centralised appointment management | 100% of interviews scheduled through the application |
| Accurate arrival/departure tracking | Arrival and departure recorded for every scheduled visit that occurs |
| Visibility of delayed arrivals | Delay shown automatically for every check-in |
| No untracked departures | Every missed checkout generates an alert; time from alert to recorded departure is measurable |
| Improved coordination | TA can see arrival/departure status without contacting Security |
| Accountability | All actions traceable via the audit log |

**Overall objective:** Establish a centralised interview appointment and visitor tracking process that enables the TA team to manage interview schedules and the Security team to monitor interviewee entry and exit from the office premises.

---

## 13. Glossary

| Term | Definition |
|---|---|
| TA | Talent Acquisition team |
| Check-in | Security recording an interviewee's actual arrival |
| Check-out | Security recording an interviewee's actual departure |
| Expected departure | Interview time + duration, auto-calculated |
| Grace period | Time after expected departure before an alert fires |
| Pending checkout | Checked in, past expected departure + grace, not checked out |
| No-show | Interviewee who never arrives; no alert generated |
| DPDP Act | Digital Personal Data Protection Act, 2023 (India) |
| IST | Indian Standard Time |

---

## 14. Sign-off

| Role | Name | Signature | Date |
|---|---|---|---|
| TA Team Lead | | | |
| Security Head | | | |
| IT / InfoSec Representative | | | |
| Legal / Compliance | | | |
