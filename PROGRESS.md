# ATG — Progress

> Single source of truth for project state. Every session reads this first and updates it before ending. Keep entries short and factual.

## Current state
- **Current phase:** Phase 1 — Foundation, auth and roles
- **Phase status:** Done (2026-12-15). All done-when checks passed on the demo phone and the hosted project.
- **Next action:** Start Phase 2 (client home, garage and mechanic verification): paste the Phase 2 initiation prompt from `BUILD_PLAN.md` into a new chat.
- **Blockers:** none
- **Last updated:** 2026-12-15

## Phase tracker
| Phase | Name | Size | Status | Started | Done | Tag |
|---|---|---|---|---|---|---|
| 1 | Foundation, auth and roles | L | Done | 2026-12-15 | 2026-12-15 | `phase-1-done` |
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
- [x] 4. `0001_core_enums.sql` and `0002_profiles_auth.sql` applied and SQL-tested; "Confirm email" switched off and verified
- [x] 5. Auth screens (welcome, sign-up, OTP, login, profile), simulated OTP via `sms_outbox`, inbox and toast: built and tested with a fake backend; run against the real project on the phone
- [x] 6. Role switch sheet (Mechanic mode arrives in Phase 2, Admin only for admin accounts)
- [x] 7. Map spike and `/demo` menu v0: measured on the phone: 5.3 ms, 2% slow with blur (D-015)
- [x] Unit, widget and flow tests, analyze and format clean (117 tests)
- [x] Blackbook: phase note (draft), registers, diagrams (architecture, use case, sign-up sequence)
- [x] Done-when: sign up, see the OTP in the inbox, verify, log in after a restart, wrong code rejected, `ping()` works, on the real phone
- [x] Done-when: map stays smooth on the phone (blur kept, fallback switch available)
- [x] Commit `P1:` and tag `phase-1-done`
- [x] Screenshots S-P1-01 to S-P1-06 captured with `adb`

## Environment notes
Fill in during Phase 1 and keep current.
- Flutter and Dart versions: Flutter 3.50.3 stable, Dart 3.14.3
- Demo phone model and Android version: Samsung SM-S936B, Android 17, 1080x2340
- Emulator image: an emulator (`emulator-5554`) is available; not used yet
- Supabase project name and region (no keys here): "ATG", Frankfurt (eu-central-1). Config lives in the ignored `env/dev.json`
- Migrations applied up to: 0002
- Packages added (name, reason): see `docs/blackbook/references.md` (R-004 to R-012)
- Build notes: use `flutter build apk --profile --dart-define-from-file=env/dev.json` for honest frame timings; `android/gradle.properties` has `kotlin.incremental=false`
- Auth settings: "Confirm email" is off (verified: `mailer_autoconfirm` true). Supabase rejects `example.com` test emails
- A throwaway test account (Priya Test) exists in the project; delete it when no longer needed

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
| 2026-12-15 | 1 | Real sign-up failed with `over_email_send_rate_limit` | Fixed: human switched "Confirm email" off and saved |
| 2026-12-15 | 1 | Inbox missed a code inserted while Realtime was cold | Fixed (D-016) and verified on the phone |
| 2026-12-15 | 1 | `GlassCard` surface shrank to its content | Fixed with `StackFit.passthrough`; regression test |
| 2026-12-15 | 1 | Sign-up with `example.com` fails with `email_address_invalid` | Mapped to a clear message; use another domain for tests |
| 2026-12-15 | 1 | Kotlin incremental cache failure on Windows (two drives) | `kotlin.incremental=false` |
| 2026-12-15 | 1 | While testing I sent sign-up requests to `atg.p1.check@gmail.com`; a confirmation email may have been attempted | No leftover rows (checked). Use obviously fake addresses from now on |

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
| 2026-12-15 | 1 | Built the whole phase: theme and glass kit, gallery, config and services, router, migrations 0001 and 0002 applied and SQL-tested, auth, inbox, profile, roles, map spike, demo menu. 117 tests pass, analyze and format clean. Profile APK installed on the demo phone; welcome and sign-up render correctly. Then, with "Confirm email" off and the phone unlocked: real sign-up, wrong code, real code, restart and `ping()` all pass on the phone; fixed a missed-Realtime-event bug in the inbox and a `GlassCard` width bug; measured the map (blur kept). Screenshots captured; phase note final. 118 tests pass | Start Phase 2 |
| 2026-12-15 | Planning | Feature map, DESIGN.md, CLAUDE.md, BUILD_PLAN.md, PROGRESS.md and blackbook kit created | Start Phase 1 |

## Demo readiness (updated from Phase 6)
| Scene | Works on one device | Works on two devices | Last rehearsed |
|---|---|---|---|
| 1 Flat tyre on Baner Road | | | |
| 2 Nobody accepts | | | |
| 3 Crash on the road | | | |
| 4 Out of fuel | | | |
| 5 Mechanic onboarding | | | |
