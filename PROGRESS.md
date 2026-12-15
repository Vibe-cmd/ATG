# ATG — Progress

> Single source of truth for project state. Every session reads this first and updates it before ending. Keep entries short and factual.

## Current state
- **Current phase:** Phase 1 — Foundation, auth and roles
- **Phase status:** In progress. All code, migrations, unit/widget/flow tests and blackbook notes are done; three on-phone checks are open (see Blockers).
- **Next action:** Turn off "Confirm email" in the ATG Supabase project and save; unlock the demo phone; then run the manual checks in the Phase 1 list below (sign-up, OTP toast and inbox, wrong code, restart, `ping()`, map smoothness), record results in `docs/blackbook/test-cases.md` (TC-P1-013, 014) and the blur decision in `decisions.md`, finalise `phase-notes/PHASE-01.md`, commit with a `P1:` message and tag `phase-1-done`.
- **Blockers:** (1) Server still has "Confirm email" on (`mailer_autoconfirm: false`), so real sign-up fails with `over_email_send_rate_limit`. (2) Supabase management API was in scheduled maintenance until about 15:00 GMT on 2026-12-15. (3) Demo phone was locked, so the map smoothness measurement has not run.
- **Last updated:** 2026-12-15

## Phase tracker
| Phase | Name | Size | Status | Started | Done | Tag |
|---|---|---|---|---|---|---|
| 1 | Foundation, auth and roles | L | In progress | 2026-12-15 | | |
| 2 | Client home, garage and mechanic verification | L | Not started | | | |
| 3 | Nearby mechanics and request engine | L | Not started | | | |
| 4 | Live job, chat and billing | L | Not started | | | |
| 5 | Chatbot, emergency, fuel and media | L | Not started | | | |
| 6 | Crash detection and Demo Director | L | Not started | | | |
| 7 | Testing, release and blackbook | M | Not started | | | |

Status values: Not started, In progress, Blocked, Done.

## Current phase checklist
Copy the task list of the current phase from `BUILD_PLAN.md` here when the phase starts, and tick items as they finish.

- [x] 1. Flutter project `atg` (`com.atg.anytimegarage`), kit in place, `git init`, `env/dev.json` ignored, packages vetted and logged
- [x] 2. Glass Haven theme, tokens, bundled Plus Jakarta Sans, glass widget kit, `reduceEffects`, `/gallery`
- [x] 3. `AppConfig`, service interfaces with simulated implementations and providers, go_router with role redirect
- [x] 4. `0001_core_enums.sql` and `0002_profiles_auth.sql` applied and SQL-tested; "Confirm email" still to be switched off (open)
- [x] 5. Auth screens (welcome, sign-up, OTP, login, profile), simulated OTP via `sms_outbox`, inbox and toast: built and tested with a fake backend; not yet run against the real project
- [x] 6. Role switch sheet (Mechanic mode arrives in Phase 2, Admin only for admin accounts)
- [x] 7. Map spike and `/demo` menu v0: built; smoothness not yet measured on the phone
- [x] Unit, widget and flow tests, analyze and format clean (117 tests)
- [x] Blackbook: phase note (draft), registers, diagrams (architecture, use case, sign-up sequence)
- [ ] Done-when: sign up, see the OTP in the inbox, verify, log in after a restart, wrong code rejected, `ping()` works, on the real phone
- [ ] Done-when: map stays smooth on the phone, or the blur fallback is chosen and logged
- [ ] Commit `P1:` and tag `phase-1-done`
- [ ] Screenshots S-P1-01 to S-P1-06 captured (human)

## Environment notes
Fill in during Phase 1 and keep current.
- Flutter and Dart versions: Flutter 3.50.3 stable, Dart 3.14.3
- Demo phone model and Android version: Samsung SM-S936B, Android 17, 1080x2340
- Emulator image: an emulator (`emulator-5554`) is available; not used yet
- Supabase project name and region (no keys here): "ATG", Frankfurt (eu-central-1). Config lives in the ignored `env/dev.json`
- Migrations applied up to: 0002
- Packages added (name, reason): see `docs/blackbook/references.md` (R-004 to R-012)
- Build notes: use `flutter build apk --profile --dart-define-from-file=env/dev.json` for honest frame timings; `android/gradle.properties` has `kotlin.incremental=false`
- Auth settings: Supabase rejects `example.com` test emails; "Confirm email" must be off

## Deviations from the plan
Anything built differently from `DESIGN.md` or `BUILD_PLAN.md`, with the reason. Mirror significant ones in `docs/blackbook/decisions.md`.

| Date | Phase | Deviation | Reason | Approved by |
|---|---|---|---|---|
| 2026-12-15 | 1 | Only the packages Phase 1 uses were added; sensors_plus, fl_chart, pdf, printing, image_picker, record, audioplayers are vetted but added in their own phases | Leaner Android build; each is still vetted now | Pending human review |
| 2026-12-15 | 1 | Uses `material_ui` instead of `package:flutter/material.dart` | Flutter 3.50 deprecates the built-in Material library (D-006) | Pending human review |
| 2026-12-15 | 1 | `lib/core/router/` imports feature screens | A router has to know its screens; features still import only `lib/core` | Pending human review |
| 2026-12-15 | 1 | `/map/spike` is reachable without login | Lets the map be checked before sign-up works (D-013) | Pending human review |
| 2026-12-15 | 1 | `SimMover` not built; other live services are stubs | `SimMover` is needed from Phase 4 | Per plan |
| 2026-12-15 | 1 | Supplied logo PNG not bundled; in-code mark used | Clashes with Glass Haven; 1.2 MB (D-010) | Pending human review |
| 2026-12-15 | 1 | Key passed as `publishableKey`, still the legacy anon JWT in `dev.json` | `anonKey` is deprecated (D-012) | Pending human review |

## Issues and fixes
| Date | Phase | Issue | Fix or status |
|---|---|---|---|
| 2026-12-15 | 1 | Real sign-up fails with `over_email_send_rate_limit` | Server has "Confirm email" on. Human to switch it off in the ATG project and save, then recheck `mailer_autoconfirm` |
| 2026-12-15 | 1 | Sign-up with `example.com` fails with `email_address_invalid` | Mapped to a clear message; use another domain for tests |
| 2026-12-15 | 1 | Kotlin incremental cache failure on Windows (two drives) | `kotlin.incremental=false` |
| 2026-12-15 | 1 | While testing I sent sign-up requests to `atg.p1.check@gmail.com`; a confirmation email may have been attempted | Use obviously fake addresses from now on; check `auth.users` for leftover rows once Supabase maintenance ends |

## Deferred items
Things consciously pushed back (Later list, polish leftovers).

| Item | From phase | Reason | Revisit in |
|---|---|---|---|
| Add remaining vetted packages | 1 | Not needed yet | Phases 4 to 6 |
| `SimMover` | 1 | Needed only for live job tracking | Phase 4 |
| Server-side OTP check | 1 | Simulated scope (L-004) | Later, optional |
| Integration tests (`integration_test/`) | 1 | Fake-backend flow tests cover Phase 1 | Phase 7 |

## Session log
Newest first. One entry per session: date, phase, what changed, what is next.

| Date | Phase | Summary | Next |
|---|---|---|---|
| 2026-12-15 | 1 | Built the whole phase: theme and glass kit, gallery, config and services, router, migrations 0001 and 0002 applied and SQL-tested, auth, inbox, profile, roles, map spike, demo menu. 117 tests pass, analyze and format clean. Profile APK installed on the demo phone; welcome and sign-up render correctly. Real sign-up blocked by the server's "Confirm email" setting and a Supabase maintenance window; map smoothness not measured (phone locked). Blackbook notes, registers and diagrams written | Finish the open checks, then commit and tag |
| 2026-12-15 | Planning | Feature map, DESIGN.md, CLAUDE.md, BUILD_PLAN.md, PROGRESS.md and blackbook kit created | Start Phase 1 |

## Demo readiness (updated from Phase 6)
| Scene | Works on one device | Works on two devices | Last rehearsed |
|---|---|---|---|
| 1 Flat tyre on Baner Road | | | |
| 2 Nobody accepts | | | |
| 3 Crash on the road | | | |
| 4 Out of fuel | | | |
| 5 Mechanic onboarding | | | |
