# ATG — Progress

> Single source of truth for project state. Every session reads this first and updates it before ending. Keep entries short and factual.

## Current state
- **Current phase:** Phase 2 — Client home, garage and mechanic verification
- **Phase status:** Built, tested and committed (2026-12-15), **waiting on the human**: the hosted project does not have migrations 0003 and 0004 yet, so the done-when checks have not been run on the phone with the real backend.
- **Next action:** Human applies 0003 and 0004, runs both SQL tests, makes their account admin, then runs the hand tests below. After that, start Phase 3 (nearby mechanics and request engine) with the Phase 3 prompt from `BUILD_PLAN.md`.
- **Blockers:** migrations 0003 and 0004 not applied to the hosted project (human step).
- **Last updated:** 2026-12-15

## Phase tracker
| Phase | Name | Size | Status | Started | Done | Tag |
|---|---|---|---|---|---|---|
| 1 | Foundation, auth and roles | L | Done | 2026-12-15 | 2026-12-15 | `phase-1-done` |
| 2 | Client home, garage and mechanic verification | L | Built; hosted checks pending | 2026-12-15 | | `phase-2-done` |
| 3 | Nearby mechanics and request engine | L | Not started | | | |
| 4 | Live job, chat and billing | L | Not started | | | |
| 5 | Chatbot, emergency, fuel and media | L | Not started | | | |
| 6 | Crash detection and Demo Director | L | Not started | | | |
| 7 | Testing, release and blackbook | M | Not started | | | |

Status values: Not started, In progress, Blocked, Done.

## Current phase checklist
Phase 2 tasks from `BUILD_PLAN.md`.

- [x] 1. `0003_vehicles.sql` and garage (list, add, edit, delete, default, expiry chips)
- [x] 2. Home matching mockup A (differences listed in `docs/blackbook/phase-notes/PHASE-02.md` section 5)
- [x] 3. Live map screen (simulated: tap or area chip; live: geolocator with permissions)
- [x] 4. `0004_mechanics_admin.sql`: tables, buckets, policies, RPCs
- [x] 5. Mechanic onboarding wizard and status screens
- [x] 6. Admin queue and detail; Mechanic mode in the role switch with the online toggle only when approved; `supabase/README.md` has the admin SQL and storage steps
- [x] Official logo from `requirements/ATG-logo.png` (extra request)
- [x] Tests: 183 Dart tests pass; SQL tests pass on a local PostgreSQL engine (18 checks, mutation-checked); analyze and format clean
- [x] Blackbook: phase note (draft), registers, ER fragment, verification activity diagram
- [ ] Apply migrations 0003 and 0004 on the hosted project and run both SQL tests (human)
- [ ] Done-when on the phone with the real backend (human, list below)
- [ ] Screenshots S-P2-01 to S-P2-06 (human or adb)
- [x] Commit `P2:` and tag `phase-2-done`

### Hand tests for the human (after applying the migrations)
1. Home: with a saved default vehicle it shows `Model · PLATE` and "Petrol · Baner, Pune". Demo menu, pick Katraj: Home now says Katraj.
2. Garage: add a vehicle with an insurance date 10 days ahead: chip reads "Expires in 10 days". Add a second, make it default, delete the default: the other one is promoted. Adding the same plate again is refused calmly.
3. Live map: tap elsewhere or pick an area chip: marker and pill move. Recentre returns.
4. Register as a mechanic with a second test account (use a fake, non-`example.com` address): four steps with sample images, "We're reviewing your application".
5. As admin (role switch, Admin): queue shows it with "0/3 docs approved". Open it, approve the three documents (previews load), Approve mechanic is now enabled. Approve.
6. As the mechanic: status shows Verified, switch Online on, then off.
7. Reject path: reject another application with a reason, the mechanic sees the reason, taps "Fix and resubmit", sends again, it returns to the queue.
8. Suspend path: suspend an approved mechanic with a reason: they are forced offline and cannot go online.

## Environment notes
Fill in during Phase 1 and keep current.
- Flutter and Dart versions: Flutter 3.50.3 stable, Dart 3.14.3
- Demo phone model and Android version: Samsung SM-S936B, Android 17, 1080x2340
- Emulator image: an emulator (`emulator-5554`) is available; not used yet
- Supabase project name and region (no keys here): "ATG", Frankfurt (eu-central-1). Config lives in the ignored `env/dev.json`
- Migrations applied up to: 0002 (0003 and 0004 written and tested locally, not yet applied)
- Packages added (name, reason): see `docs/blackbook/references.md` (R-004 to R-016); Phase 2 added geolocator and image_picker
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
| 2026-12-15 | 2 | Mechanic and vehicle writes go through RPCs or column grants instead of the "owner insert" RLS rows in `DESIGN.md` | RLS cannot stop a mechanic editing their own `verification` (D-019) | Pending human review |
| 2026-12-15 | 2 | `mechanic_profiles` has no public read policy yet | Phase 3 `nearby_mechanics` exposes public fields (D-020) | Pending human review |
| 2026-12-15 | 2 | Supplied logo bundled, reversing D-010 | The college expects the official logo (D-018) | Requested by the human |
| 2026-12-15 | 2 | Map "drag the pin" is tap-to-move plus area chips | No built-in draggable marker (D-022) | Pending human review |
| 2026-12-15 | 2 | Added `geolocator` and `image_picker` | Live location and document pickers; vetted on pub.dev (R-015, R-016) | Pending human review |
| 2026-12-15 | 2 | Migrations were not applied by me | Storage policies are on the "ask before" list (D-024) | Per `CLAUDE.md` |

## Issues and fixes
| Date | Phase | Issue | Fix or status |
|---|---|---|---|
| 2026-12-15 | 1 | Real sign-up failed with `over_email_send_rate_limit` | Fixed: human switched "Confirm email" off and saved |
| 2026-12-15 | 1 | Inbox missed a code inserted while Realtime was cold | Fixed (D-016) and verified on the phone |
| 2026-12-15 | 1 | `GlassCard` surface shrank to its content | Fixed with `StackFit.passthrough`; regression test |
| 2026-12-15 | 1 | Sign-up with `example.com` fails with `email_address_invalid` | Mapped to a clear message; use another domain for tests |
| 2026-12-15 | 1 | Kotlin incremental cache failure on Windows (two drives) | `kotlin.incremental=false` |
| 2026-12-15 | 2 | Registration screen showed a full-screen error card with no Back button when the tables were missing | Fixed in code (Back pill, card sized to content); not re-run on the phone |
| 2026-12-15 | 2 | OpenStreetMap credit hidden behind the map card | Fixed (card lifted); not re-run on the phone |
| 2026-12-15 | 2 | Chips overflowed on the mechanic dashboard | Fixed (`Wrap`), widget test |
| 2026-12-15 | 1 | While testing I sent sign-up requests to `atg.p1.check@gmail.com`; a confirmation email may have been attempted | No leftover rows (checked). Use obviously fake addresses from now on |

## Deferred items
Things consciously pushed back (Later list, polish leftovers).

| Item | From phase | Reason | Revisit in |
|---|---|---|---|
| Add remaining vetted packages | 1 | Not needed yet | Phases 4 to 6 |
| `SimMover` | 1 | Needed only for live job tracking | Phase 4 |
| Server-side OTP check | 1 | Simulated scope (L-004) | Later, optional |
| Integration tests (`integration_test/`) | 1 | Fake-backend flow tests cover Phases 1 and 2 | Phase 7 |
| Avatar upload screen (`avatars` bucket is ready) | 2 | Not needed for the demo flow (L-012) | Phase 7 polish |
| Public read of approved mechanics | 2 | Arrives with `nearby_mechanics` (D-020) | Phase 3 |
| Draggable map pin | 2 | Tap-to-move is enough (D-022) | Optional |
| Re-check the three Phase 2 layout fixes on the phone | 2 | Found on the phone, fixed after the last build | Next device session |

## Session log
Newest first. One entry per session: date, phase, what changed, what is next.

| Date | Phase | Summary | Next |
|---|---|---|---|
| 2026-12-15 | 2 | Built the whole phase: migrations 0003 and 0004 with SQL tests (18 checks pass on a local PostgreSQL engine, mutation-checked), vehicles and garage, Home per mockup A, live map, mechanic wizard and status screens, admin queue and detail, official logo and launcher icon, profile links. 183 Dart tests pass, analyze and format clean. Debug build checked on the phone against the hosted project before the migrations: Home and map render, missing-table screens fail calmly; found and fixed three layout bugs. Not applied or run on the hosted project: migrations 0003 and 0004 | Human applies the migrations and runs the hand tests; then Phase 3 |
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
