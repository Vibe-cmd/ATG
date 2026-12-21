---
phase: 7
name: Testing and release (7a)
status: draft          # final after the human's hand-tests listed in section 12
dates: 2026-12-21 to 2026-12-21
maps_to_chapters: [7, 8]
---

# Phase 7 — Testing and release (7a)

## 1. Objective
Prove that the app built in Phases 1 to 6 works as one piece, on a release build, and that it fails calmly. No features were added. The old 7b (blackbook) is now Phase 9; three rehearsal laps, backup recordings and the rehearsal APK moved to the end of Phase 8 because they drive the Demo Director that Phase 8 removes (decision D6 in `docs/PHASE_8_PLAN.md`).

## 2. What was built
| Module | Purpose | Main files |
|---|---|---|
| Integration tests | The happy path and the escalation path on a real engine (fake backend) | `integration_test/app_flow_test.dart` |
| QA checklist | Every Must and Should feature, cross-cutting checks and five failure drills, with evidence | `docs/QA_CHECKLIST.md` |
| adb driver | A small Python driver that taps the app by label for repeatable device runs | `tools/adb_driver/` |
| Fixes | Stale mechanic status; early "Signal lost"; Realtime echo | `role_switch_sheet.dart`, `live_job_text.dart`, `live_job_view.dart`, `realtime_service.dart` |
| Release build | Skips Android lint's `lintVital` tasks | `android/build.gradle.kts` |

## 3. How it works
The integration tests start the real `AtgApp` with the Phase 3 test harness (fake backend through Riverpod overrides), hold the SOS button for 1.5 s, play the mechanic through the backend, and walk to payment and review (test 1) or to the widened search, the helpline sheet and cancel (test 2). The QA run used the release APK on an emulator against the hosted project, driven by `tools/adb_driver` (uiautomator dump, find a label, tap it).

"Signal lost" rule (`signalLost()` in `live_job_text.dart`): only while the mechanic is on the way; with a position, it means that position is older than 12 s; with none yet, 12 s since the screen first saw the mechanic set off.

## 4. Data changes
None. No migrations.

## 5. Screens
No new screens.

## 6. Design decisions
- D-082: skip `lintVital*` so the release build passes on JDK 17 (open: JDK 21 in 8.final).
- D-083: the Realtime job channel echoes to the sender (`self: true`); the role filter drops own messages.

## 7. Tests
| Test ID | What it proves | Result |
|---|---|---|
| TC-P7-001 | Baseline before changes: 583 tests, analyze and format clean | Pass |
| TC-P7-002 | Integration: happy path and escalation | Pass |
| TC-P7-003 | Release build (failed first, passes after the lint skip) | Pass after workaround |
| TC-P7-004 | Release APK, scenes 1 to 5 once | Partial (one lap, D6) |
| TC-P7-005 | Stale mechanic status after switching role | Pass in test |
| TC-P7-006 | Things seen and followed up | Fixed, not a bug, by design, or within target |
| TC-P7-007 | Five failure drills | Pass (emulator only) |
| TC-P7-008 | Emulator process vanished four times | Observed |
| TC-P7-009 | "Signal lost" and live positions on one phone | Pass |
| TC-P7-010 | Full suite after the fixes | Pass |

Summary on 2026-12-21: 588 Dart tests (unit and widget) pass, two integration tests pass on the emulator, `flutter analyze` and `dart format` clean. SQL tests were not touched (no migrations).

## 8. Issues and fixes
| Symptom | Cause | Fix |
|---|---|---|
| Release build crashed in `lintVital` | Android lint needs a newer JDK than Flutter's JDK 17 | Skipped the lint gate (D-082); JDK 21 is an open decision |
| Mechanic screen kept "Pending review" after the same person approved themselves as admin | The mechanic data was cached | Refresh on switching to Mechanic (test first) |
| "Signal lost" in the first seconds of a trip | The chip fired on "no position yet" | `signalLost()` waits for a position or 12 s; the channel also echoes to the sender |
| Emulator vanished mid-run, four times | Unknown (environment) | Restarted headless; watchdog in `tools/adb_driver/ui.py` |
| Quote button looked merged in the accessibility dump | Reading error | Not a bug; a semantics test now guards it |

## 9. References used
None added.

## 10. Simulated parts and limitations
- L-048: the release build skips Android's `lintVital` check.
- L-049: offline on the live job screen replaces the whole screen with a retry card.

## 11. Code excerpts worth quoting
| File and lines | Why it is worth showing |
|---|---|
| `lib/core/utils/live_job_text.dart` (`signalLost`) | A small pure rule with a unit test that decides a visible warning |
| `integration_test/app_flow_test.dart` | The two flows a viva panel will ask about |

## 12. Open items for the human
- Hand-tests marked in `docs/QA_CHECKLIST.md`: map popup, photo and voice note, PDF invoice, glovebox expiry chips, a physical shake, two physical phones.
- Screenshots: none new in 7a.
- Decide D8 (JDK 21 or keep the lint skip) before 8.final.
