# Test case register

Add cases while building a feature. Fill "Actual" and "Status" only after the test has really been run. Status values: Pass, Fail, Not run, Blocked. A failed case stays in the table with the fix noted in the phase note.

| ID | Phase | Type | Feature | Steps or input | Expected | Actual | Status |
|---|---|---|---|---|---|---|---|
| TC-P1-001 | 1 | Unit | Simulated OTP | Generate a code and verify it with the same value | Verified true | `test/core/otp_service_test.dart`: right code returns ok, then the code is used up | Pass |
| TC-P1-002 | 1 | Unit | Simulated OTP | Verify with a wrong value | Verified false | Wrong code returns wrong; 5 wrong codes lock until a new code is sent | Pass |
| TC-P1-003 | 1 | Unit | Validators | Names, emails, 8+ char passwords, Indian mobile numbers (normalised to +91), 6-digit codes | Valid accepted, invalid rejected with a message | `test/core/validators_test.dart` | Pass |
| TC-P1-004 | 1 | Unit | Route guard | Signed out, unverified, verified client, mechanic, admin visiting each area | Redirects follow the role rules; unverified users held on OTP | `test/core/route_guard_test.dart` | Pass |
| TC-P1-005 | 1 | Unit | Dialer safety | Demo profile provider reads `dialerServiceProvider` | It is `DemoDialer`; dialling never opens a real call | `test/core/services_test.dart` | Pass |
| TC-P1-006 | 1 | Unit | Live stubs | Call each unbuilt live service | `UnimplementedError` thrown | `test/core/services_test.dart` | Pass |
| TC-P1-007 | 1 | Widget | Glass kit | GlassCard blur and reduceEffects, GlassPill, PrimaryCta, SosButton (1.5 s hold, early release cancels, quick tap does not fire), SwipeToAccept, StatusTimeline semantics | As described | `test/widgets/glass_widgets_test.dart`, 27 pass | Pass |
| TC-P1-008 | 1 | Widget | Sign-up and OTP flow (fake backend) | Sign up, one OTP sent, wrong code rejected, right code lands on Home, lockout, inbox shows code, toast appears, sign out | As described | `test/features/auth_flow_test.dart` | Pass |
| TC-P1-009 | 1 | Widget | Login and restart (fake backend) | Wrong password, verified user, unverified user to OTP, network failure, stored session restored, profile load failure shows retry | As described | `test/features/auth_flow_test.dart` | Pass |
| TC-P1-010 | 1 | Widget | Profile, roles, demo menu, gallery | Save profile, invalid trusted-contact number, role switch sheet, admin switch, fake call sheet, ping, position picker, gallery scroll without build errors | As described | `test/features/auth_flow_test.dart`; whole suite 117 pass on 2026-12-15 | Pass |
| TC-P1-011 | 1 | SQL | Privacy and role rules | `supabase/tests/0002_profiles_sms_rls.test.sql` run on the hosted project: sign-up trigger, profile and SMS isolation, role escalation blocked, `set_active_role`, admin read, anon blocked, `ping()` | Every assertion passes, transaction rolled back | Result "ALL PASSED"; tables empty afterwards | Pass |
| TC-P1-012 | 1 | Manual | Look on the demo phone | Profile APK on Samsung SM-S936B, open welcome and sign-up | Glass Haven look, Plus Jakarta Sans, no overflow | Both screens rendered correctly (screenshots viewed in the session) | Pass |
| TC-P1-013 | 1 | Manual | Real sign-up, OTP, restart, wrong code, `ping()` on the phone | Sign up with a fake address, read OTP in toast and inbox, verify, restart app | Account created, OTP shown, session survives restart | Server answered `over_email_send_rate_limit` because "Confirm email" is still on (`mailer_autoconfirm: false`); Supabase also in scheduled maintenance | Blocked |
| TC-P1-014 | 1 | Manual | Map smoothness on the phone | Open map spike on a profile build, pan and zoom, read the frame pill | Average frame time and slow-frame percentage recorded; blur kept or fallback chosen | Phone was locked when tried | Not run |

Types: Unit, Widget, SQL, Integration, Manual, Failure drill.
IDs: `TC-P<phase>-<nnn>`.
