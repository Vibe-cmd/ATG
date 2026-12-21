---
phase: 6
name: Crash detection and Demo Director
status: draft          # becomes final after the human's hand tests (TC-P6-013, TC-P6-014)
dates: 2026-12-17 to 2026-12-17
maps_to_chapters: [4, 5, 6]
---

# Phase 6 — Crash detection and Demo Director

## 1. Objective
Two things. First, crash detection: the phone feels a hard hit, then stillness, counts down, and on zero sends an SOS and a text with a map link to the trusted contact. Second, the Demo Director: one screen that lets a presenter run five scenes on a single phone, with a bot playing the mechanic and a one-tap reset, so the demo is repeatable with no manual database edits. Item 6 of the plan (`admin_stats`, seeded history, analytics) was **not** built: the human said to do it only if told to.

## 2. What was built
| Module | Purpose | Main files |
|---|---|---|
| Crash detector | Pure state machine, time injected | `lib/features/crash/domain/crash_detector.dart`, `gforce_buffer.dart` |
| Crash models and presets | Settings, presets, ranges, events | `lib/core/models/crash.dart` |
| Sensors | Accelerometer, simulated impact, merged for the demo | `lib/core/services/crash_sensor_service.dart` |
| Contact alert | SMS with a map link on a crash and on an ordinary SOS | `lib/core/services/crash_alert_service.dart` |
| Crash controller and host | Sensor to detector to countdown to SOS; the overlay that opens the countdown | `lib/features/crash/providers/crash_controller.dart`, `widgets/crash_host.dart` |
| Crash screens | Settings, live graph and test mode, countdown, Drive mode tile on Home | `lib/features/crash/screens/`, `lib/features/home/widgets/drive_mode_card.dart` |
| Crash database | Two tables and two RPCs | `supabase/migrations/0012_crash.sql` |
| Demo database | `demo_registry`, `demo_seed`, `demo_reset`, `demo_bot_act` | `supabase/migrations/0013_demo.sql` |
| Bot | Plays the simulated mechanic through the real rules | `lib/features/demo/domain/bot_engine.dart`, `widgets/bot_host.dart` |
| Scenes | Five scenes, Prepare = reset then set the environment | `lib/features/demo/domain/scenes.dart` |
| Director | Scenes, Bot, Triggers, Data, Demo accounts, Environment | `lib/features/demo/screens/demo_menu_screen.dart`, `widgets/director_sections.dart`, `providers/director_providers.dart` |
| Presenter checklist | Items that tick themselves and items ticked by hand | `lib/features/demo/screens/presenter_checklist_screen.dart` |
| Demo accounts | Sign in or create; seed SQL | `lib/features/demo/domain/demo_accounts.dart`, `supabase/seed/demo_accounts.sql` |
| Demo script | Narration, taps, two-phone setup, failure table | `docs/DEMO_SCRIPT.md` |

## 3. How it works
**Crash detection** (diagram: `diagrams/crash-state-machine.mmd`). Inputs: accelerometer magnitude in g, the current speed, the clock, and the saved settings. Steps: a sample at or above the threshold (and, if the preset asks, a speed at or above the minimum) makes a candidate; quiet samples (within 0.15 g of 1 g) move it to confirming; quiet for the stillness time starts the countdown; a hit gets stillness time plus 10 seconds to be followed by stillness or it was a drop. In the countdown the driver can tap "I'm OK"; at zero the controller sends the SOS.
```
sample(g, now, speed):
  if idle and g >= threshold and (speed gate passes): candidate, remember peak and time
  if candidate/confirming:
     if window over and not still long enough: idle (a drop)
     elif g >= threshold: stay candidate, restart stillness
     elif quiet: confirming; if quiet for stillness seconds: countdown
     else: candidate, restart stillness
  if countdown and now - start >= countdown seconds: sosSent (or "test" in test mode)
```
Presets: Low 6.0 g / 8 s / 30 s / 20 km/h, Medium 4.0 / 6 / 20 / 15, High 3.0 / 4 / 15 / 10, Demo 2.0 / 2 / 10 / none.

**On sosSent** the controller creates an accident SOS request, logs an emergency event with source `crash_detect`, logs a crash event and sends the trusted contact an SMS (simulated inbox) with a map link. In test mode the outcome is `test` and nothing is sent.

**Demo Director.** Preparing a scene calls `demo_reset` (admin only), then sets the simulated position, time warp, escalation timer, bot, hold-back, Drive mode and the Demo crash preset. With Bot mode on, `BotHost` watches the presenter's active request; when it is searching, `BotEngine` calls `demo_bot_act` for accept, en route, (a simulated drive broadcast on the job channel), arrived, start, quote, and complete, retrying complete until the client accepts the quote. `demo_bot_act` runs the real RPCs as the simulated mechanic by setting the JWT claims inside a security-definer function and restoring them after every step.

## 4. Data changes
- Migrations: `0012_crash.sql`, `0013_demo.sql`. (The plan called them 0011 to 0013; 0011 was taken in Phase 5 by a revoke. `0014_admin_stats` is unused because item 6 was not built.)
- Tables: `crash_settings` (one row per user), `crash_events` (outlives its request), `demo_registry` (the 20th table; DESIGN.md said 19).
- RLS: `crash_settings` and `crash_events` have a select-own policy (admins read all) and no direct write grant. `demo_registry` has RLS on, no policies, all privileges revoked from the API roles.
- RPCs: `save_crash_settings` (ranges 1.5 to 10 g, 1 to 15 s, 5 to 60 s, 0 to 120 km/h; every flag needs a value), `log_crash_event` (peak above 0 and at most 50 g; linked request must be the caller's), `demo_seed`, `demo_reset` (returns the counts it removed), `demo_bot_act` (replaces the 0006 two-argument version).
- Storage: none.
- Seed: `supabase/seed/demo_accounts.sql` (idempotent; no password in it).

## 5. Screens
| Route | Purpose | Screenshot IDs |
|---|---|---|
| `/settings/crash` | Presets, thresholds, live graph, test mode | S-P6-01, S-P6-02 |
| `/crash/countdown` | The countdown with "I'm OK" | S-P6-03 |
| `/inbox` | The contact alert with the map link | S-P6-04 |
| `/demo` | The Demo Director | S-P6-05, S-P6-06 |
| `/demo/checklist` | The presenter checklist | S-P6-06 |

## 6. Design decisions
D-067 pure state machine; D-068 presets and ranges; D-069 a hit needs stillness; D-070 RPC-only writes; D-071 contact alert on crash and on SOS; D-072 merged demo sensor; D-073 `demo_registry`; D-074 `demo_bot_act`; D-075 client-driven bot; D-076 presenter roles at rest; D-077 demo accounts without a committed password; D-078 Prepare = reset + environment; D-079 item 6 not built; D-080 packages.

## 7. Tests
| Test ID | What it proves | Result |
|---|---|---|
| TC-P6-001 to 006 | Crash detector, models, sensors, alert, controller, screens | Run (local), 106 tests pass |
| TC-P6-007 | `0012_crash.test.sql`: RLS, ranges, ownership, anon and no-user refused | Run on the local engine: ALL PASSED; mutations 16 of 17 caught (1 equivalent) |
| TC-P6-008 | `0013_demo.test.sql`: registry privacy, seed, bot chain, refusals, fuel, reset, five scenes twice | Run on the local engine: ALL PASSED; mutations 19 of 19 caught |
| TC-P6-009 to 011 | Bot engine, scenes (each twice in a row), Director UI, bot mode through two complete jobs | Run (local), 53 tests pass |
| TC-P6-012 | Refusal and failure messages | Run (local) |
| TC-P6-013 | Real accelerometer on the phone | Partly run on the S25+: reads 1.00 g at rest, simulated impact spikes the graph; no real shake |
| TC-P6-014 | Five scenes on the hosted project, one phone and two | Partly run: scene 3 once on the S25+ (Prepare 1.3 s, SOS, SMS, Reset 0.3 s); the rest **not run** |
| TC-P6-015 | `0012` and `0013` applied to the hosted project; `0012` SQL test as written; smoke test of seed, two jobs and two resets | Run on the hosted project 2026-12-21: pass (reset 0.007 s and 0.002 s; baseline restored both times) |
Summary: 580 Dart tests (421 at the end of Phase 5, so 159 new), all passing; 7 and 13 new SQL sections on the local engine. `flutter analyze` and `dart format` clean.

"Run every scene twice in a row to prove reset works" is proved here at two levels: in SQL (`0013_demo.test.sql` runs each of the five scenes twice with a reset between, plus a final back-to-back check) and in Dart (`scenes_test.dart` prepares each scene twice, and `director_ui_test.dart` runs the bot through two complete jobs in a row). On the hosted project a smaller version was run (TC-P6-015: two complete jobs with a reset between, baseline restored exactly both times); the five scenes themselves have **not** been run on the hosted project through the app or on a phone.

## 8. Issues and fixes
| Symptom | Cause | Fix |
|---|---|---|
| Home screen test: "Won't start" chip pushed off an 800 px screen | A full-width Drive mode card | Compact Drive tile beside the vehicle chip |
| `UnmountedRefException` when the settings screen was disposed | A notifier set from `dispose` after the container was torn down | `if (ref.mounted)` guard |
| Test: the bot stopped after "En route" | `await sub.cancel()` on a finished test stream never completed under fake time | `unawaited(sub.cancel())`; harmless in production |
| Test: the bot stopped when the job finished | The completed request leaves the active slot, which looked like a cancel | A one-second grace before stopping on a missing request |
| SQL mutation: the caller's identity was not checked after a refused bot step | The test only checked after the first, un-impersonated step | Test now checks after en route and after a refused start; 19 of 19 caught |
| SQL mutation: the "no user" guards in the crash RPCs were not tested | Anon was refused by the grant before the guard ran | A test calls both as a signed-in role with no user behind the token |
| After Prepare, holding SOS said "We cannot find that request" (emulator, hosted) | Reset deleted the open request on the server but the app's streams kept it | `forgetResetData` invalidates the request providers after every successful reset; `DirectorEnvironment.dataWasReset` for Prepare; 2 tests |
| After Reset, Become a mechanic did not return (emulator) | The cached profile, mechanic and documents were not re-read | `forgetResetData` also refreshes them |
| Swipe to accept never accepted on a real screen (two-device test) | The pill shrank to its label in a loose column; the drag distance assumed the full width | The pill fills its row; widget test written first |

## 9. References used
R-030 sensors_plus, R-031 fl_chart.

## 10. Simulated parts and limitations
L-040 foreground heuristic; L-041 a drop followed by stillness; L-042 real sensor not tested; L-043 bots only in the demo; L-044 demo accounts and the manual seed step; L-045 storage files stay after a reset; L-046 hosted checks are database-only (the migrations are applied; the scenes are not run on a phone).

## 11. Code excerpts worth quoting
| File and lines | Why it is worth showing |
|---|---|
| `lib/features/crash/domain/crash_detector.dart` (`sample`, `_expireIfLate`, `_advance`) | The whole decision in about 60 lines, with no clock or plugin |
| `supabase/migrations/0013_demo.sql` (`demo_bot_act`) | Impersonating a simulated mechanic inside one function and restoring the caller, with the refusal of a real mechanic |
| `lib/features/demo/domain/bot_engine.dart` (`drive`) | The bot as an ordinary client of the real rules |

## 12. Open items for the human
- `0012_crash.sql` and `0013_demo.sql` are applied to the hosted project (2026-12-21, TC-P6-015), `DEMO_PASSWORD` is set, the four demo accounts exist and `demo_accounts.sql` is run. Screenshots S-P6-01 to 06 are captured.
- Hand tests: the rehearsal ran on two emulators on 2026-12-21 (scenes 1 to 5 twice each, the two-device test, the sensor-injected shake). Still open and optional: a physical shake and a two-physical-phone run (TC-P6-013 and TC-P6-014 are Partial).
- S-P6-01 to S-P6-06 are captured (2026-12-21). Retake them without the music chip in the status bar if the figures need it.
- Decide whether to build item 6 (`admin_stats`) now or leave it.
