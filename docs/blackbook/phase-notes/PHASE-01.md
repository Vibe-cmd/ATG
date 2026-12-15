---
phase: 1
name: Foundation, auth and roles
status: final
dates: 2026-12-15 to 2026-12-15
maps_to_chapters: [3, 4, 5]
---

# Phase 1 — Foundation, auth and roles

## 1. Objective
Lay the base every later phase stands on: the Glass Haven look as reusable widgets, the configuration and service layer that keeps every outside dependency replaceable, a Supabase database with privacy rules from the first migration, and sign-up, login, simulated phone verification and role switching. This serves the core job (a stranded driver reaching a verified mechanic quickly) by making the app trustworthy and calm to use before any request logic exists.

## 2. What was built
| Module | Purpose | Main files |
|---|---|---|
| Theme and tokens | Glass Haven colours, radii, glass settings, text styles, bundled Plus Jakarta Sans | `lib/core/theme/` |
| Glass widget kit | GlassCard, GlassPill, StatusChip, OrbBackground, PrimaryCta, SosButton (1.5 s hold), SwipeToAccept, QuickReplyChip, KvTile, AvatarBadge, StatusTimeline, `reduceEffects` flag | `lib/core/widgets/glass/` |
| Gallery | Every widget in every state, for review | `lib/features/gallery/` |
| Config | `AppConfig` from dart-define values, `SimProfile` (demo or live) | `lib/core/config/` |
| Service layer | Interfaces and simulated versions for location, routing, places, OTP, SMS, payment, realtime, crash sensor, dialer; live versions are stubs | `lib/core/services/` |
| Router | go_router with the full route list and a pure, unit-tested redirect function | `lib/core/router/` |
| Auth | Welcome, sign-up, OTP, login, splash | `lib/features/auth/` |
| Inbox | Simulated SMS inbox and toast | `lib/features/inbox/` |
| Profile and roles | Profile screen, role switch sheet, placeholder homes | `lib/features/profile/`, `lib/features/roles/`, `lib/features/home/` |
| Map spike | Tinted OpenStreetMap over Pune, simulated position, frame-time pill | `lib/features/map/` |
| Demo menu v0 | Simulation profile, position picker, ping, fake call, gallery link | `lib/features/demo/` |
| Database | Enums, `ping()`, `profiles`, sign-up trigger, `sms_outbox`, RLS, `set_active_role()` | `supabase/migrations/0001`, `0002` |

## 3. How it works
Sign-up, simulated OTP and first login: see `diagrams/signup-sequence.mmd`. Architecture: `diagrams/architecture.mmd`. Use cases: `diagrams/use-case.mmd`.

Route redirect (inputs: current location, whether the session is loading, signed in, profile state; output: a redirect path or none):
1. `/demo`, `/gallery` and `/map/spike` are always allowed.
2. Session loading goes to `/splash`; signed out may only see welcome, sign-up and login.
3. Signed in but profile loading or missing goes to `/splash`.
4. Unverified users are held on `/otp` (and may open `/inbox` to read the code).
5. Verified users leave the entry pages for the home of their active role and stay inside that role's area.

Simulated OTP: a 6-digit code is created in the app, written to `sms_outbox` for the user, and shown by a toast and the inbox through Realtime. It expires after 5 minutes and locks after 5 wrong attempts until a new code is sent.

## 4. Data changes
- Migrations: `supabase/migrations/0001_core_enums.sql`, `0002_profiles_auth.sql`, both applied to the hosted project on 2026-12-15.
- Tables: `profiles` (one row per person, no foreign key to `auth.users`; roles non-empty, active role must be one of the roles, unique lower-case email), `sms_outbox`.
- RLS: `profiles` select own or admin, update own; `sms_outbox` select own or admin, insert own, update own. Column grants limit profile edits to seven columns.
- RPC functions: `ping()` (health check, returns time), `set_active_role(new_role)` (refuses a role the user does not hold), `is_admin()` (helper), trigger function `handle_new_user()` (creates the profile on sign-up; never reads roles from sign-up metadata).
- Realtime: `sms_outbox` added to the publication.
- Storage: none yet.

## 5. Screens
| Route | Purpose | Screenshot IDs |
|---|---|---|
| `/welcome` | Entry with the headline, three trust pills, Create account and Log in | |
| `/signup` | Create account form | S-P1-03 |
| `/otp` | Enter the simulated code | S-P1-04 |
| `/inbox` | Simulated SMS list | S-P1-05 |
| `/login` | Log in | |
| `/profile` | Details, trusted contact, role, log out | S-P1-06 (sheet) |
| `/gallery` | Widget kit | S-P1-01 |
| `/map/spike` | Map with glass pill | S-P1-02 |
| `/demo` | Demo menu v0 (long-press the logo) | |

## 6. Design decisions
D-001 to D-005 (kit decisions) plus D-006 `material_ui`, D-007 column grants and role RPC, D-008 client-side simulated OTP, D-009 SECURITY DEFINER helpers, D-010 in-code logo, D-011 packages added per phase, D-012 `publishableKey`, D-013 spike screens always reachable, D-014 Kotlin incremental off. D-015 keep the blur on by default (measured), D-016 inbox reloads after Realtime subscribes.

## 7. Tests
| Test ID | What it proves | Result (run / not run / failed) |
|---|---|---|
| TC-P1-001 to 006 | OTP, validators, route guard, dialer safety, live stubs | run, pass (63 unit tests in `test/core`) |
| TC-P1-007 | Glass widgets behave (hold time, semantics, reduce effects) | run, pass (27) |
| TC-P1-008 to 010 | Sign-up, OTP, login, restart, profile, roles, demo menu, gallery with a fake backend | run, pass (27) |
| TC-P1-011 | Users cannot read each other's profile or SMS rows; role escalation blocked | run on the hosted project, ALL PASSED |
| TC-P1-012 | Look on the demo phone (welcome, sign-up) | run, pass |
| TC-P1-013 | Real sign-up, wrong code, real code, restart and `ping()` on the phone | run, pass |
| TC-P1-014 | Map smoothness on the phone: 5.3 ms and 2% slow with blur, 2.8 ms and 0% without | run, pass |
| TC-P1-015 | Inbox gets a code inserted while Realtime is cold | failed first, pass after fix |
| TC-P1-016 | Glass surface fills the card | failed on old code, pass after fix |

Summary on 2026-12-15: 118 Flutter tests (63 unit, 28 widget, 27 flow) pass; `flutter analyze` and `dart format` clean; one SQL test file passes. No integration tests yet.

## 8. Issues and fixes
| Symptom | Cause | Fix |
|---|---|---|
| Sign-up showed a generic error | Supabase rejects `example.com` addresses (`email_address_invalid`) and the app did not map that code | Mapped to "That email address was not accepted"; use another domain for tests |
| Sign-up then failed with "Too many attempts" | The server still had "Confirm email" on (`mailer_autoconfirm: false`), so it tried to send mail and hit `over_email_send_rate_limit` | Human turned it off and saved; `mailer_autoconfirm` now reads true |
| Inbox empty after sign-up although the OTP row was in `sms_outbox` | Realtime was cold-starting after the maintenance window; the stream loaded the empty inbox and the insert arrived before the subscription was live, so the event was missed | `SupabaseSmsOutboxStore.watch` reloads once the subscription is confirmed and every 5 s if Realtime fails (D-016) |
| Cards with short content looked narrower than their shadow (Demo menu) | `GlassCard` used loose `Stack` constraints, so the surface shrank to its content | `StackFit.passthrough` on both stacks; regression test added |
| `dumpsys gfxinfo` showed 0 frames | Flutter's surface is not tracked by it | Used the in-app frame pill instead |
| SOS hold fired at about 1.6 s | `onTapDown` adds a delay | Switched to a pointer `Listener`; test checks the 1.5 s hold |
| Unverified users bounced off `/inbox` | Redirect rule too strict | Unverified users may open `otp` and `inbox` |
| Android build failed in Kotlin incremental cache | Project on D:, pub cache on C: | `kotlin.incremental=false` (D-014) |
| `PrimaryCta` label overflowed on narrow widths | Fixed-size text in a Row | Label is `Flexible` with ellipsis |
| Encoding damage in one Dart file after a scripted edit | Python used cp1252 on Windows | Repaired; edits now use UTF-8 explicitly |

## 9. References used
R-001 to R-014.

## 10. Simulated parts and limitations
L-004 phone verification flag editable and checked in the app; L-005 SMS simulated; L-006 live service implementations are stubs; L-007 public OSM tile server; L-008 logo not bundled. Earlier: L-001 location, L-002 OTP.

## 11. Code excerpts worth quoting
| File and lines | Why it is worth showing |
|---|---|
| `supabase/migrations/0002_profiles_auth.sql` (column grants, `set_active_role`) | Privacy by construction: users cannot edit roles |
| `lib/core/router/route_guard.dart` (`resolveRedirect`) | A pure function that holds every navigation rule, easy to test |
| `lib/core/widgets/glass/sos_button.dart` | Hold-to-confirm with a progress ring and cancel on drag |
| `lib/core/services/providers.dart` | Demo profile forces the fake dialer |

## 12. Open items for the human
- Screenshots S-P1-01 to S-P1-06 were captured by `adb` on 2026-12-15. The map and gallery shots show a Samsung music pill in the status bar; retake them if that matters for the blackbook.
- Decide whether to keep the supplied logo PNG (D-010).
- A throwaway test account exists in the ATG project (Priya Test, `atg.phase1.test@mailinator.com`); delete it from the dashboard when no longer needed.
- Admin role switching on the phone was covered by widget tests only; to try it for real, run the SQL in `supabase/README.md` for the test account and reopen the app.
