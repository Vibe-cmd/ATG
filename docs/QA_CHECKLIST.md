# QA checklist (Phase 7a)

Run on 2026-12-21. What each column means:

- **Auto** is the automated evidence: test case IDs in `docs/blackbook/test-cases.md`. Widget tests use fake services; they prove the logic and the screen, not the hosted backend.
- **Release APK** is what I walked on the release build (`app-release.apk`) on emulator `atg_p4`, against the hosted project, signed in as Demo Presenter, driven with `tools/adb_driver`. "Not walked" means exactly that.
- **Status:** Pass, Pass (auto only), Deferred (with the reason) or Not built.

An emulator run is not a phone run. Rows marked "hand-test" need a person with the S25+.

## Must

| Feature | Auto | Release APK (7a) | Status |
|---|---|---|---|
| Sign-up and login with simulated OTP | TC-P1-001, 002, 008, 009 | Session survived an app kill and a relaunch; sign-up was done on the phone in Phase 1 (TC-P1-013) | Pass |
| Role switch (Client, Mechanic, Admin) | TC-P1-010, TC-P7-005 | Client, Mechanic and Admin switched on one phone; found and fixed a stale Mechanic status (TC-P7-005) | Pass (the fix has a widget test; the approve-yourself path was not re-run on a device) |
| Garage: vehicles, default, auto-attached | TC-P2-009, 010 | Garage opens with the default vehicle (Alto 800); the request carries it. Add, edit and delete not walked | Pass (add, edit, delete auto only) |
| Live location (simulated, Pune) | TC-P2-004 | Area shows "Baner, Pune"; denying the location permission changes nothing in the demo profile (drill D4) | Pass |
| Nearby mechanics map with popups | TC-P3-009 | Map shows 4 verified nearby, pins and a ranked list. The popup did not open from a label tap over adb (pins are not in the accessibility tree) | Pass (auto); popup hand-test |
| SOS and booking, accept and decline | TC-P3-010, 011, TC-P7-002 | SOS held 1.5 s, "Sent to 4 verified mechanics", bot accepted (scenes 1 to 4). Decline not walked | Pass (decline auto only) |
| Client location unlock on accept | TC-P1-011 (SQL), TC-P3-001 | Not walked as a separate check | Pass (auto only) |
| Live tracking with ETA | TC-P4-005, 008, TC-P7-009 | Marker, route, ETA and distance counted down smoothly, no "Signal lost" (after the fix) | Pass |
| Chat | TC-P4-009 | Message sent and shown with time and "Sent" | Pass |
| History for both sides | TC-P4-010 | History opens and is empty after Reset; the finished job lists in widget tests | Pass (auto); hand-test after a paid job |
| Nearby fuel stations | TC-P5-005, 007 | Opens with Petrol, Diesel, CNG, EV filters and a map | Pass |
| Emergency screen with calling and logging | TC-P1-005, TC-P5-004, 006 | All five numbers listed with the nearest hospital; the 1033 call opened the demo call sheet and never dialled (scene 2) | Pass |
| Rule-based chatbot with triage handoff | TC-P5-001, 002, 003 | Scene 4: Out of fuel, Petrol, Order fuel delivery | Pass |
| Mechanic sign-up, documents, admin approval | TC-P2-011, 012 | Scene 5 end to end: wizard, three documents and selfie, admin approved each, mechanic Verified, Online | Pass |
| SOS auto-escalation | TC-P3-007, 011, TC-P7-002 | Scene 2: 4 mechanics at 5 km, 9 at 10 km, then "No one has answered yet" and the helpline | Pass |
| Simulated SMS inbox | TC-P1-015 | Contact alert with the map link arrived (scene 3). The unread badge clears only when a message is tapped (by design) | Pass |
| Demo Director | TC-P6-009 to 012, 016 to 018 | Scenes 1 to 5 prepared and ran; reset 0.5 to 2.4 s, once 6.9 s | Pass for one lap; three laps deferred to 8.final |

## Should

| Feature | Auto | Release APK (7a) | Status |
|---|---|---|---|
| Crash-detection SOS with settings | TC-P6-001 to 006 | Scene 3: Drive mode, Simulate impact, countdown, SOS sent, contact alerted. The real accelerometer was not shaken | Pass; shake hand-test (TC-P6-013 stays Partial) |
| Fuel delivery | TC-P5-009, 010, 011 | Scene 4: 5 L petrol at 572.50, mechanic delivered, paid by UPI | Pass |
| Start-job OTP | TC-P4-007 | Not separately walked (the bot starts the job) | Pass (auto only) |
| Photo and voice note with a request | TC-P5-012 | Not walked on the device | Pass (auto only); hand-test |
| Quote, simulated payment and PDF invoice | TC-P4-006, 010 | Quote 600 accepted (also under a slow network), paid by UPI, receipt number shown. The PDF was not opened | Pass; PDF hand-test |
| Smart mechanic ranking | TC-P3-006 | Ranked list with minutes and rating shown on the map screen | Pass |
| Trusted contact alert | TC-P6-004 | Scene 3: contact alerted, SMS in the inbox | Pass |
| Digital glovebox | TC-P2-001, TC-P2-009 | The garage shows Insurance, PUC and Service as "Not set"; the expiry chips were not walked | Pass (auto only) |
| Ratings and reviews | TC-P4-010 | Scene 1: 5 stars and a review sent | Pass |
| Admin analytics and hotspot map | none | Not built: Phase 6 item 6 was not requested (D-079) | Not built |

## Cross-cutting

| Check | Evidence | Status |
|---|---|---|
| Two devices | One device plus the bot only. TC-P4-014 and TC-P6-014 stay Partial | Deferred to 8.final (the console runs two devices); hand-test |
| Permissions denied | Drill D4: location and notifications revoked; the app opens and the demo runs. The live-profile denial paths are unit tests (TC-P2-004) | Pass |
| Low or no internet | Drills D1 and D3 below | Pass, with a limit (L-049) |
| App killed mid-job | Drill D5 below | Pass |
| Release APK installs and launches | 65.9 MB, installed, launched, signed in | Pass |
| Rows that need the Director or rehearsals | Three laps, backup recordings, rehearsal APK | Deferred to 8.final (D6) |

## Failure drills

| ID | Drill | What I did | Result |
|---|---|---|---|
| D1 | Network off | Wi-Fi and data off for 25 s on an open job | A calm card: "We could not load your request. Try again". The app did not crash, and the job came back when the network returned. The whole screen is replaced while offline, not just the live part (L-049) |
| D2 | OSRM blocked | iptables REJECT to `router.project-osrm.org` on the emulator, scene 1 | Bot and ETA kept working. The route drew as a straight line between the two dots. No error shown. Map tiles are a separate host and still loaded |
| D3 | Supabase slow | Emulator network `gsm` speed with a `gprs` delay, Accept quote | Done in 5.4 s with a "Saving" state; no double submit |
| D4 | Permission denied | Location and notification permissions revoked, app relaunched | Home, map and the demo run normally (the demo profile has simulated location) |
| D5 | App killed mid-job | `am force-stop` during "Work in progress", relaunch | Home shows "Open your request in progress"; tapping it returns to the same job with its quote |
