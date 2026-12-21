# ATG — Progress

> Single source of truth for project state. Every session reads this first and updates it before ending. Keep entries short and factual.

## Current state
- **Current phase:** Phase 7 — Testing and release (7a). Done 2026-12-21, tag `phase-7a-done`. Next: Phase 8.
- **Phase status:** 7a done in its reduced scope (D6). 588 Dart tests pass, `flutter analyze` and `dart format` clean, the two integration tests (`integration_test/app_flow_test.dart`) pass on an emulator, the release APK (65.9 MB) builds, installs and launches. `docs/QA_CHECKLIST.md` is written and run: every Must and Should row is Pass, Pass (auto only) with a hand-test noted, Deferred with a reason, or Not built (admin analytics, D-079). Five failure drills passed on the release build (network off, OSRM blocked, Supabase slow, permission denied, app killed mid-job). **Bugs found and fixed in 7a:** the Mechanic screen kept "Pending review" after approving yourself as admin on one phone (TC-P7-005); "Signal lost" showed in the first seconds of a healthy trip, and the Realtime job channel did not echo to the sender so the presenter's bot could not reach the client map on the same phone (TC-P7-009, D-083). **Open:** the release build skips Android lint's `lintVital` because it crashes on JDK 17 (D-082, L-048, decision D8 for 8.final). **Moved to 8.final (D6):** three rehearsal laps from the console, backup screen recordings outside the repo, the rehearsal APK. Everything else from earlier phases is as in the Phase 6 entry in the session log.
- **Next action:** Start Phase 8 with chunk 8.1 (core, lexicon and evaluation harness, tests first), using the Phase 8 prompt in `BUILD_PLAN.md`; the plan is `docs/PHASE_8_PLAN.md` (decisions D1 to D8 are recorded there). Pause for the human's review after 8.1 (lexicon and intents) and after 8.3 (evaluation numbers). Settle D8 (JDK 21 or keep the lint skip) before 8.final. Optional for the human: a physical shake and a two-physical-phone run (TC-P6-013, TC-P6-014 remain Partial), hand-tests marked in `docs/QA_CHECKLIST.md` (map popup, photo and voice note, PDF invoice, glovebox chips), and screenshots on a phone. The S25+ is signed in as Demo Presenter (Priya Test's account is signed out; her password is needed to sign back in).
- **Blockers:** None. Everything is pushed to https://github.com/Vibe-cmd/ATG (tags `phase-5-done`, `phase-6-done`, `phase-7a-done`).
- **Last updated:** 2026-12-21

## Phase tracker
| Phase | Name | Size | Status | Started | Done | Tag |
|---|---|---|---|---|---|---|
| 1 | Foundation, auth and roles | L | Done | 2026-12-15 | 2026-12-15 | `phase-1-done` |
| 2 | Client home, garage and mechanic verification | L | Done | 2026-12-15 | 2026-12-15 | `phase-2-done` |
| 3 | Nearby mechanics and request engine | L | Done | 2026-12-16 | 2026-12-16 | `phase-3-done` (local tag) |
| 4 | Live job, chat and billing | L | Built, SQL verified on hosted; hand tests pending | 2026-12-16 | | `phase-4-done` (local tag) |
| 5 | Chatbot, emergency, fuel and media | L | Built, local checks pass; hosted apply and hand tests pending | 2026-12-16 | | `phase-5-done` (local tag) |
| 6 | Crash detection and Demo Director | L | Built; hosted apply done; every scene rehearsed twice on emulators (physical-phone shake and two-physical-phone run not done); item 6 not built | 2026-12-17 | 2026-12-21 | `phase-6-done` |
| 7 | Testing and release (7a) | M | Done (reduced scope: rehearsals moved to 8.final) | 2026-12-21 | 2026-12-21 | `phase-7a-done` |
| 8 | Typed-text chatbot and a separate demo console | L | Not started; plan and kickoff done 2026-12-21 (`docs/PHASE_8_PLAN.md`) | | | |
| 9 | Blackbook assembly (was 7b) | M | Not started | | | |

Status values: Not started, In progress, Blocked, Done.

## Current phase checklist
Phase 7a tasks from `BUILD_PLAN.md` (reduced scope, see D6).

- [x] 1. analyze, format, 588 tests; integration tests (happy path, escalation) pass on the emulator
- [x] 2. `docs/QA_CHECKLIST.md` written and run; Director- and rehearsal-dependent rows deferred to 8.final
- [x] 3. Failure drills: network off, OSRM blocked, Supabase slow, permission denied, app killed mid-job (all pass; one limitation, L-049)
- [x] 4. Release APK built, installed and launched (the three laps, recordings and rehearsal APK moved to 8.final)
- [x] 5. `test-cases.md` (TC-P7-001 to 010) and `limitations.md` (L-048, L-049) finalised; adb driver saved in `tools/adb_driver/` with a README; JDK 17 lint workaround recorded as open decision D8 (D-082)

## Phase 6 checklist (kept for reference)
Phase 6 tasks from `BUILD_PLAN.md`.

- [x] 1. `0012_crash.sql` (`crash_settings`, `crash_events`, `save_crash_settings`, `log_crash_event`) and the `crash_detector.dart` state machine, tests first (30 detector tests, 7 SQL sections)
- [x] 2. Accelerometer and simulated impact sensors (merged in the demo profile), settings screen with presets and thresholds, live g-force graph and test mode, Drive mode tile on Home
- [x] 3. Countdown screen; on zero: accident SOS, `emergency_events` (source `crash_detect`), `crash_events`, trusted-contact SMS with a map link in the simulated inbox; the same contact alert on an ordinary SOS when enabled
- [x] 4. `0013_demo.sql` (`demo_registry`, `demo_seed`, `demo_reset` admin only, `demo_bot_act` simulated mechanics only; SQL test first) and the `BotEngine`/`BotHost` that play a mechanic through every step with configurable delays
- [x] 5. Demo Director: Scenes (five), Bot, Triggers (simulate impact, force no-accept, fake SMS), Data (reset, set up bots), Demo accounts, Environment; presenter checklist; `docs/DEMO_SCRIPT.md`. Every scene prepared twice in a row in SQL, in the scene tests, and the bot driven through two complete jobs in a row in a widget test
- [ ] 6. **Not built (not requested):** `admin_stats`, seeded history, analytics, S-P6-07
- [x] Tests: 580 Dart tests (421 before), 20 new SQL sections on the local engine, mutations 16 of 17 (1 equivalent) and 19 of 19; `flutter analyze` and `dart format` clean; debug APK builds
- [x] Blackbook: `PHASE-06.md`, registers (D-067 to D-080, R-030 and R-031, TC-P6-001 to 014, L-040 to L-046, S-P6-01 to 06), new diagram `crash-state-machine.mmd`, updated ER diagram
- [x] `DESIGN.md`, `BUILD_PLAN.md` numbering note, `supabase/README.md`, `tools/sql_local/README.md` updated
- [x] Apply `0012` and `0013` on the hosted project (done by Claude through the connector on 2026-12-21 at the human's request; `0012_crash.test.sql` ran clean there; a smaller demo smoke test ran two jobs with a reset between, reset 0.007 s and 0.002 s; TC-P6-015)
- [x] Create the four demo accounts (signed in from the Director on the S25+) and run `seed/demo_accounts.sql` (done 2026-12-21: accounts created by Claude driving the phone over adb; seed run through the connector, then Set up demo mechanics in the app)
- [ ] Hand tests on the phone (below), with the hosted backend (human)
- [x] Screenshots S-P6-01 to S-P6-06 (taken over adb on the S25+ on 2026-12-21; the status bar shows the owner's music chip, which One UI would not let me hide)
- [x] Commit `P6:` and tag `phase-6-done` (local; the open boxes above are the human's)

### Phase 6 deviations worth reading
- `demo_registry` is a 20th table (DESIGN.md said 19) and `demo_bot_act` has a new three-argument signature that replaces the 0006 one (D-073, D-074).
- The presenter account is a client and an admin at rest, not all three roles; it gains the mechanic role in scene 5 and Reset removes it, so scene 5 can run twice (D-076).
- Demo accounts are created by signing in from the Director with `DEMO_PASSWORD` from the gitignored `env/dev.json`; `seed/demo_accounts.sql` is then run once by hand (D-077, L-044).
- Migrations are numbered 0012 and 0013 (the plan says 0011 and 0012) because 0011 was used in Phase 5; 0014 is unused.
- Reset leaves photos and voice notes that were uploaded to storage; crash settings and vehicles persist across a reset (L-045).
- Added `sensors_plus` 7.1.1 and `fl_chart` 1.3.2 (R-030, R-031).
- `BUILD_PLAN.md` suggests splitting the phase after item 3; the request covered the whole phase, so it was built in one go with a separate commit for the crash part.

### Hand tests for the human (Phase 6)
Apply the two migrations first, set `DEMO_PASSWORD`, sign in once as each demo account, run `seed/demo_accounts.sql` (`supabase/README.md`, `docs/DEMO_SCRIPT.md` section 1).
1. (Partly done 2026-12-21: the live graph reads 1.00 g at rest on the S25+ and Simulate impact spikes it; a real shake is not done.) Crash, real sensor: Profile, Crash detection, turn on, pick Demo. Test mode: shake the phone firmly and watch the graph. Home: turn Drive mode on, shake firmly, hold still: the countdown opens. Tap "I'm OK": it stops and a `cancelled` row is logged. Do it again and wait: an accident SOS is created and the SMS appears in the inbox (S-P6-01 to 04).
2. (Done 2026-12-21 as Demo Presenter on the S25+: countdown, SOS sent, SMS with map link, Reset clears it.) Crash, button: Demo Director, Triggers, Simulate impact: same result without shaking.
3. Director: Prepare each of the five scenes in turn (signed in as Demo Presenter) and run it from `docs/DEMO_SCRIPT.md`. After each, Prepare the same scene again and run it a second time: it must start clean with no manual database edits. Time the reset (it must be under 10 seconds).
4. Two phones: Phone A as Demo Client, Phone B as Demo Mechanic (online), Bot mode off, scene 1 with a person as the mechanic.
5. Refusal: in the SQL editor `select public.demo_bot_act(...)` against a request held by Demo Mechanic is refused (the SQL test covers it; this is the hosted check).
6. Fill in the Demo readiness table below.

## Phase 5 checklist (kept for reference)
Phase 5 tasks from `BUILD_PLAN.md`.

- [x] 1. Chatbot: `flows.json` (five flows, shown to the human and approved before wiring), engine, screen, Home replies, triage handoff to the request and the mechanic's chips
- [x] 2. `0009_emergency_places.sql` and the Emergency screen (demo call sheet, logged taps, nearest hospital). SQL test written first
- [x] 3. `tools/fetch_pune_places.dart` (1,037 real OpenStreetMap places bundled) and the fuel stations screen (works with no network)
- [x] 4. `0010_fuel_media.sql` (`fuel_prices` demo rates, `request-media` bucket), the fuel delivery screen, routing only to fuel mechanics, no quote on a fuel job, the admin Master data screen. SQL test written first
- [x] 5. Photo and voice note in the request builder, uploaded to `request-media`, visible to the mechanic only after accept; the chatbot's Out of fuel path opens fuel delivery
- [x] Tests: 421 Dart tests (298 before), 21 new SQL checks (7 and 14), mutations 8 of 10 (2 equivalent) and 15 of 15; `flutter analyze` and `dart format` clean; debug APK builds
- [x] Blackbook: `PHASE-05.md`, registers (D-051 to D-066, R-026 to R-029, TC-P5-001 to 017, L-030 to L-039, S-P5-01 to 06), new diagrams `chatbot-flow.mmd` and `fuel-order-sequence.mmd`, updated ER and job lifecycle
- [x] `DESIGN.md`, `supabase/README.md`, `tools/sql_local/README.md` updated
- [x] Apply `0009`, `0010`, `0011` and `seed/places_seed.sql` on the hosted project (done by me on 2026-12-16 at the human's request)
- [ ] Run both SQL test files on the hosted project (optional, human; they roll back)
- [ ] Hand tests on the phone (below), with the hosted backend (human)
- [ ] Screenshots S-P5-01 to S-P5-06 (human or `adb`)
- [x] Commit `P5:` and tag `phase-5-done` (local; the open boxes above are the human's)

### Phase 5 deviations worth reading
- The app reads the bundled places file, not `places_cache` (D-056).
- Fuel types at stations without tags are guessed (D-057, L-032); hospitals include clinics (L-033).
- Emergency numbers were not verified against an official source (R-029, L-036).
- The photo and voice note are simulated in the demo profile; the live camera and microphone were not run (L-034).
- This file had two stray blocks (a session row inside the phase tracker and four deviation rows after the Demo readiness table); they were moved to the session log and the deviations table.

### Hand tests for the human (Phase 5)
Apply the two migrations and the seed first. Demo profile, position Baner Road. Admin steps need an admin account (`supabase/README.md`).
1. Chatbot: Home bubble, tap Won’t start, then Clicks, no crank. The end panel says "Likely dead battery" under "What mechanics will see". Find a mechanic: the builder opens with that chip and Dead battery chosen. Send. On a mechanic device the card shows the chip.
2. Chatbot paths: Out of fuel then Petrol opens Fuel delivery; Out of fuel then CNG offers the pumps; Accident then "Yes" opens the Emergency screen; Warning light then Tyre pressure continues in the flat-tyre questions.
3. Emergency: Home, Ambulance tile. Tap Ambulance: the fake call sheet appears and nothing is dialled. Put the phone in airplane mode and tap another tile: it still works. In Supabase, `select * from emergency_events` has your taps.
4. Fuel stations: Home, Fuel tile. With airplane mode on, the list and pins still load. Tap Diesel, CNG, EV: the list changes. Tap a station: a route and a time appear; Clear removes it.
5. Fuel delivery: open Fuel delivery (chatbot Out of fuel, or `/fuel/delivery`), pick Petrol and 5 L: 5 × ₹104.50 + ₹50 = ₹572.50, labelled "Demo rates". Order. Only a mechanic who offers fuel delivery sees the card (the seed has three). The mechanic accepts, drives, arrives, enters the start code: there is no quote button and the screen says the price is fixed. Mark job done; the client sees ₹572.50 and pays. History shows the order.
6. Rates: as admin open Master data (button on the queue screen), change petrol to 110 and the fee to 60, Save. The next fuel order reads ₹610. An order already placed keeps ₹572.50.
7. Media: in the request builder add a photo and record a short voice note, send. The mechanic's card does not show them. After accept, the job screen shows the photo and a Play button. A second mechanic who was offered the request cannot open them.
8. Emergency numbers: as admin, change a number in Master data and reopen Emergency: the tile shows it. Put it back.

## Phase 4 checklist (kept for reference)
Phase 4 tasks from `BUILD_PLAN.md`.

- [x] 1. `0007_messages_job.sql` (messages, `verify_start_otp` with the lock, `save_mechanic_position`); the tightened `set_request_status` is in 0008 (D-040). SQL tests written first
- [x] 2. `SimMover` (unit tested), broadcast `loc:{id}` every 2 s, last point saved every 15 s
- [x] 3. Client live job screen (both markers, route, ETA pill, status timeline, start-code card, call, chat); mechanic job screen (client pin, Start driving, I've arrived, code entry)
- [x] 4. Chat: glass bubbles, realtime, unread badge, read ticks, closed on finished jobs
- [x] 5. `0008_billing.sql` (quotes, payments, reviews, RPCs; completed needs an accepted quote when one exists)
- [x] 6. Quote builder and complete; client quote accept and decline; simulated payment (UPI, card, cash); review sheet; PDF invoice
- [x] 7. History for both sides with detail, invoice and rebook; the mechanic's Today tile shows simulated earnings; Home shows the request in progress or an unpaid bill
- [x] Demo menu time warp x1, x5, x10
- [x] Tests: 298 Dart tests (238 before), 21 SQL checks, 9 mutations killed; `flutter analyze` and `dart format` clean
- [x] Blackbook: `PHASE-04.md`, registers (D-039 to D-050, R-024 and R-025, TC-P4-001 to 015, L-022 to L-029, S-P4-01 to 08), three new diagrams and updated state machine and ER
- [x] `DESIGN.md`, `supabase/README.md`, `tools/sql_local/README.md` updated
- [x] Apply 0003 to 0008 and the seed on the hosted project; run the SQL tests (0003 to 0008 applied; 0005 to 0008 re-run through the connector on 2026-12-16 with no exception, TC-P4-013)
- [ ] Done-when on two devices with the real backend (human): client side partly done by Claude (TC-P4-016); the mechanic side, start code, quote, payment, review, invoice and history with a paid job are still open (TC-P4-014)
- [ ] Screenshots S-P4-01 to S-P4-08: S-P4-01 (static marker) and S-P4-03 (one tick) captured with `adb` on 2026-12-16; the rest need the mechanic side
- [x] Commit `P4:` and tag `phase-4-done` (local; the tag marks the code, the three open boxes above are the human's)

### Phase 4 deviations worth reading
- The completed-needs-accepted-quote rule is in 0008, not 0007 (the quotes table is created there; D-040).
- A wrong start code returns an answer instead of raising (D-039).
- The `loc:{id}` channel is public, protected by the request id (D-045, L-022).
- In the demo profile a trip that would start within 0.5 km of the client starts 1.5 km south-west instead (D-046).
- Seeded "bot" mechanics still only accept; they do not drive, chat or quote (L-025). The full flow needs two real accounts.

### Hand tests for the human (Phase 4)
Two devices: the phone is the client (Priya Test or another account with a vehicle), the emulator or a second phone is an approved mechanic. Demo profile on both. Use the Demo menu (long-press the logo, or `/demo`) on each.
1. Mechanic device: Demo menu, set the simulated position to a far area (for example Aundh) **before** going Online (going online saves that position). Client device: leave it at Baner Road.
2. Client: hold SOS. Mechanic: swipe to accept. The mechanic screen becomes "You have the job".
3. Mechanic: Start driving. Client: the marker appears and moves along a street route, the ETA pill falls, "Help is on the way". In the Demo menu of the **mechanic** device pick x5 or x10: the marker visibly speeds up.
4. Chat from either side: the message appears on the other in under 2 s, ticks turn double once read, the Chat pill shows an unread count.
5. Mechanic: I've arrived. Client: the four-digit start code appears. Mechanic: enter a wrong code: "4 tries left"; five wrong codes lock it for 60 s. Enter the right one: both screens say "Work in progress".
6. Mechanic: Send a quote (add a line or two). Client: Accept quote (or Decline, then the mechanic sends a new one). Mechanic: Mark job done is enabled only after acceptance.
7. Client: Pay (UPI), wait for the receipt, rate the mechanic, open the invoice (print preview) and check the total. Mechanic: "Paid" appears, the Today tile shows the amount, the mechanic's rating changed.
8. Both: History shows the job; open it. Client: "Book <mechanic> again" opens the request form prefilled. The chat of the finished job is read-only.
9. Cancel check: start another SOS, accept, then cancel on the client; the mechanic sees "The client cancelled this job".

## Phase 3 checklist (kept for reference)
Phase 3 tasks from `BUILD_PLAN.md`.

- [x] 1. `0005_nearby.sql` and `supabase/seed/pune_seed.sql` (14 mechanics, 3 with fuel delivery, the mockup characters). Coordinates checked against OpenStreetMap; three area centres changed (see below)
- [x] 2. `rankMechanics` (unit tested against the SQL numbers) and the nearby mechanics screen (mockup B plus speciality chips, masked phone, Call through `DialerService`, ETA with straight-line fallback)
- [x] 3. `0006_requests.sql`: tables and RPCs. SQL tests were written first and failed first
- [x] 4. `price_estimator.dart` and the request builder; the SOS hold goes straight to broadcast
- [x] 5. Searching screen: radar, 90 s countdown, widening, tow and helpline offer
- [x] 6. Mechanic dashboard incoming card (mockup C), swipe to accept, details unlock after accept; "Bot accepts" in `/demo`
- [x] Tests: ranking golden values equal the SQL; 55 new Dart tests; 24 SQL checks; 7 mutations killed; parallel accept on PostgreSQL 17
- [x] Blackbook: `PHASE-03.md`, registers (D-026 to D-038, R-019 to R-023, TC-P3-001 to 015, L-015 to L-021, S-P3-01 to 06), five new diagram sources and the ER diagram
- [x] `DESIGN.md` updated (19 tables, `request_start_codes`, `request_counterpart`, verified seed coordinates)
- [x] Apply 0005, 0006 and the seed on the hosted project; run both SQL tests (done by Claude on 2026-12-16, all passed)
- [x] Done-when on the phone with the real backend (human signed off on 2026-12-16: "Works!"; the individual hand-test results were not written down)
- [ ] Screenshots S-P3-01 to S-P3-06 (human or adb; tracked in `screenshots-log.md`, not blocking)
- [x] Commit `P3:` and tag `phase-3-done` (local)

### Seed coordinates changed (asked for in the Phase 3 prompt)
Each seed point was reverse-geocoded on OpenStreetMap (Nominatim). Three area centres were in the wrong place and are changed in `lib/core/data/pune_areas.dart`, `supabase/seed/pune_seed.sql` and `DESIGN.md`:

| Area | Was | Now | Why |
|---|---|---|---|
| Kothrud | 18.5074, 73.8077 | 18.5073, 73.8057 | Old point is in Erandwane |
| Hadapsar | 18.5089, 73.9259 | 18.4995, 73.9405 | Old point is on a Magarpatta back road, 1.9 km from Hadapsar |
| Wakad | 18.5978, 73.7600 | 18.5924, 73.7616 | Old point is in Tathawade |

The other eleven centres were right and are unchanged. Of the mechanic points, the mockup character "Rahul Patil, Shivaji Nagar Garage" is placed in Aundh (18.5612, 73.8045), not in Shivajinagar: Shivajinagar is 7.1 km from Baner Road, outside the first 5 km search radius, and the mockup story needs him about 6 minutes away. Imran Shaikh is in Baner (18.5640, 73.7660) and Suresh Kale in Wakad (18.5924, 73.7616).

### Hand tests for the human (after applying 0005, 0006 and the seed)
Use two phones or one phone plus the Demo menu. Demo profile, position Baner Road.
1. Map: Home, Mechanic dock tile. Expect "3 verified nearby" (Rahul, Imran, Suresh), a popup card for the best match with Arrives, Rating, Experience, a masked phone (`+91 90•••• 0001`) and "Send request to Rahul". Tap Call: the fake call sheet appears, nothing is dialled. Tap chips (Dead battery, Accident): the pins and count change. Pick Katraj in the Demo menu and reopen: fewer or no mechanics, with "Search wider".
2. Booking: Send request to Rahul, pick Flat tyre: estimate reads ₹200–500. Send. Searching screen shows "Sent to 1 verified mechanic".
3. SOS: Home, hold SOS 1.5 s. Searching screen at once, "Sent to N verified mechanics". Cancel request ends it; Back to home.
4. Bot: SOS again, then Demo menu, Bot accepts. Back on the request screen: "A mechanic is on it", the mechanic's name, workshop, rating, masked phone, timeline.
5. Two phones: phone B signs in as an approved mechanic, leaves the simulated position at Baner Road (going online saves that position) and switches Online. Phone A, also at Baner Road, sends an SOS. A card appears on B within about 2 s showing first name, car, distance, ETA, quote and likely cause, but no surname, registration or phone. Swipe to accept: B sees the registration, exact pin and phone; A sees accepted. If several seeded mechanics are near, they get the card too; whoever swipes first wins and the others' cards disappear.
6. Escalation: Demo menu, set "Widen the search after" to 10 s, send an SOS and wait. After 10 s: "Searching wider" with a 10 km radius; after another 10 s: "No one has answered yet" with "Call highway helpline 1033" (demo call sheet). The request stays open until you cancel.
7. OSRM blocked: in the Demo profile the nearby map already uses the straight-line guess, so ETAs read "~N min" and the screen never errors. To check the live fallback, switch to the Live profile (the Demo menu warns that calls then become real; do not tap Call or the helpline) with the phone offline: ETAs still appear with "~".

- [x] 1. `0003_vehicles.sql` and garage (list, add, edit, delete, default, expiry chips)
- [x] 2. Home matching mockup A (differences listed in `docs/blackbook/phase-notes/PHASE-02.md` section 5)
- [x] 3. Live map screen (simulated: tap or area chip; live: geolocator with permissions)
- [x] 4. `0004_mechanics_admin.sql`: tables, buckets, policies, RPCs
- [x] 5. Mechanic onboarding wizard and status screens
- [x] 6. Admin queue and detail; Mechanic mode in the role switch with the online toggle only when approved; `supabase/README.md` has the admin SQL and storage steps
- [x] Official logo from `requirements/ATG-logo.png` (extra request)
- [x] Tests: 183 Dart tests pass; SQL tests pass on a local PostgreSQL engine (18 checks, mutation-checked); analyze and format clean
- [x] Blackbook: phase note (draft), registers, ER fragment, verification activity diagram
- [x] Apply migrations 0003 and 0004 on the hosted project and run both SQL tests (human, reported done)
- [x] Done-when on the phone with the real backend (human, reported done)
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
- Emulator image: `atg_p4` (Android 36 google_apis x86_64, Pixel 6, 3 GB RAM) was created for Phase 4 and run on port 5560 (`emulator -avd atg_p4 -port 5560 -no-snapshot -no-audio -gpu swiftshader_indirect`); the other emulators belong to other sessions
- Supabase project name and region (no keys here): "ATG", Frankfurt (eu-central-1). Config lives in the ignored `env/dev.json`
- Migrations applied: 0001 to 0011, confirmed through the connector on 2026-12-16 (0009 to 0011 and `seed/places_seed.sql` applied that day) (the earlier list showing only 0001 and 0002 was taken before the human applied 0003 to 0008). The seed is in (14 simulated mechanics). SQL tests 0005 to 0008 were run on the hosted project through the connector on 2026-12-16: all four ran to the end with no exception and left nothing behind (TC-P4-013)
- SQL tools: `tools/sql_local/README.md` (PGlite and embedded PostgreSQL 17 in a scratch folder, set `ATG_SQL_TOOLS`)
- Packages added (name, reason): see `docs/blackbook/references.md` (R-004 to R-016); Phase 2 added geolocator and image_picker; Phase 3 added none (OSRM uses `dart:io`); Phase 4 added pdf and printing (R-024, R-025); Phase 5 added record and audioplayers (R-026, R-027)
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
| 2026-12-16 | 3 | Start code lives in `request_start_codes`, not `service_requests.start_otp`; 19 tables, not 18 | The assigned mechanic can read the request row and Realtime streams whole rows (D-029) | Pending human review |
| 2026-12-16 | 3 | Details unlock through `request_counterpart`; no new RLS policy on `profiles` or `vehicles` | A row policy would expose every column (D-028) | Pending human review |
| 2026-12-16 | 3 | Three seed area centres moved; Rahul placed in Aundh | OpenStreetMap check; the mockup story needs him near Baner Road (D-033) | Asked for by the human |
| 2026-12-16 | 3 | Migrations 0005, 0006 and the seed were not applied by me | Same rule as D-024; the human runs them | Per `CLAUDE.md` |
| 2026-12-16 | 3 | `tools/sql_local/` added (Node scripts, no project dependency) | The accept race needs real parallel connections; the engines are installed in a scratch folder (D-036) | Pending human review |
| 2026-12-16 | 3 | The mechanic card shows no map and hides the registration that mockup C shows; the nearby map puts the area pill on its own row | DESIGN.md section 2 privacy rule; a 360 px width (L-021) | Per DESIGN.md |
| 2026-12-16 | 3 | Three files import `ErrorCard` and `YouAreHere` from other features | Phase 2 precedent (D-038) | Pending human review |
| 2026-12-16 | 4 | Completed-needs-accepted-quote rule is in 0008, not 0007 | The rule reads `quotes`, created in 0008; migrations are append-only (D-040) | Pending human review |
| 2026-12-16 | 4 | A wrong start code is returned as an answer, with a try counter and a 60 s lock | A raised error would roll back the counter (D-039) | Pending human review |
| 2026-12-16 | 4 | `loc:{id}` broadcast channel is public, protected by the request id; the payload adds `eta_min` and `left_km` | A private channel needs policies on a Supabase-owned schema (D-045, L-022) | Pending human review |
| 2026-12-16 | 4 | Added `pdf` and `printing` | The invoice; vetted in Phase 1 (R-024, R-025) | Pending human review |
| 2026-12-16 | 4 | Migrations 0003 to 0008 and the seed were applied by Claude through the Supabase connector, at the human's request | The hosted project only had 0001 and 0002 (see the issue above); the human asked for it | Done; all SQL tests passed |
| 2026-12-16 | 5 | The app reads `assets/data/pune_places.json`, not the `places_cache` table; the table and a seed file exist | The demo must work with the network off and the data is a one-off fetch (D-056) | Pending human review |
| 2026-12-16 | 5 | Added an `open_fuel_stations` end action to the chatbot, and EV maps to a `towing` request | Fuel delivery cannot serve CNG or EV (D-052) | Approved by the human with the flows |
| 2026-12-16 | 5 | Added `record` and `audioplayers` (both vetted in Phase 1 and re-checked) | Voice note recording and playback (R-026, R-027) | Pending human review |
| 2026-12-16 | 5 | In the demo profile the photo and the voice note come from a bundled sample picture and a generated tone | An indoor demo needs no permissions or noise; same pattern as the mechanic documents (D-062, L-034) | Pending human review |
| 2026-12-16 | 5 | Two more columns on `service_requests` (`fuel_rate`, `fuel_fee`), a trigger on `quotes`, and `set_request_status` replaced in `0010` | The price is fixed at order time and a fuel job has no quote (D-058, D-060); all inside this phase's migration | Pending human review |
| 2026-12-16 | 5 | Migrations 0009 and 0010 and the places seed were first left for the human (storage policies are on the "ask before" list, D-024); the human then asked me to apply them and I did | Explicit request | Approved by the human |
| 2026-12-16 | 5 | Added `0011_revoke_fuel_trigger_execute.sql` (one `revoke`) after the security advisor flagged `_quotes_fuel_fixed()` as callable by anon and signed-in users; 0010 was left as applied | A trigger needs no EXECUTE at fire time; other trigger helpers are already revoked. Local tests still pass with 0011 | Pending human review |
| 2026-12-16 | 5 | When applying 0010 I sent a copy without the comments, typed from the repo file after a context reset without re-reading it first; I then compared every function body by hash against the repo files and the policies and bucket by eye | A mismatch would have meant the hosted schema differs from the tested file. All 9 hashes match | Checked, no change needed |
| 2026-12-16 | 5 | `ServiceRequest.copyWith` added to the model | The test fakes copied the object field by field (D-066) | Pending human review |
| 2026-12-17 | 6 | `demo_registry` added (20 tables, not 19); `demo_bot_act` now takes (request, action, payload) and the 0006 two-argument function is dropped | Reset must know which accounts are the demo's; the bot needs a quote payload (D-073, D-074) | Pending human review |
| 2026-12-17 | 6 | The presenter account is a client and an admin at rest, not all three roles | Scene 5 must start from a client who is not yet a mechanic (D-076) | Pending human review |
| 2026-12-17 | 6 | Migrations numbered 0012 and 0013; 0014 unused | 0011 was taken in Phase 5; item 6 was not requested (D-072 to D-079) | Per the Phase 5 numbering note |
| 2026-12-17 | 6 | Added `sensors_plus` and `fl_chart` | Accelerometer and the live graph (R-030, R-031) | Pending human review |
| 2026-12-17 | 6 | Phase 6 item 6 (`admin_stats`, analytics, S-P6-07) not built | The human said to do it only if told to (D-079) | Per the request |
| 2026-12-17 | 6 | 0012, 0013 and the demo seed were not applied to the hosted project | Migrations are applied only on request | Per `CLAUDE.md` |
| 2026-12-21 | 6 | `0013_demo.test.sql` was not run as written on the hosted project; a smaller smoke test was run instead | The file asserts exactly 2 bots and a named best match, but the hosted project has 14 seeded bots, so it would fail for reasons that are not bugs. The smoke test uses the real bots and rolls back by raising an error | Smoke test passed (TC-P6-015); the full file stays a local-engine test |
| 2026-12-21 | 6 | Supabase security advisor (hosted, after 0013): leaked-password protection is off (a dashboard setting for the Auth service), and `demo_registry` has RLS with no policy (intended, INFO); the executable-by-signed-in `security definer` warnings are the app's RPCs, each checks the caller | Decided by Claude at the human's request: leave it off (D-081, L-047); revisit only if the app is opened to real users | Closed |
| 2026-12-21 | 6 | Taking screenshots over adb signed the owner's own test account (Priya Test) out, and left it with a crash-settings row and two crash events from my tests | Needed the fictional demo accounts so no real phone number appears in the blackbook; the owner agreed to the sign-out | Priya's rows removed (2 events, 1 settings row); the owner needs that account's password to sign in again |
| 2026-12-21 | 6 | The trusted contact on the Priya Test account is a real-looking number (+91 86239 86043, name Harsh) | It appears on the Crash detection screen and would appear in the SMS inbox | Screenshots were retaken as Demo Presenter with the fictional contact (+91 90000 00199); S-P6-01 to 03 show no number |
| 2026-12-21 | 6 | `0012` and `0013` were applied through the connector's `apply_migration` with the comment lines left out of the SQL | Comments are not behaviour; the files in `supabase/migrations/` stay the source of truth and are unchanged | Done; function bodies match the files |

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
| 2026-12-16 | 3 | Top pill row on the nearby map and the status chips on the request screen overflowed on a 360 px width | Found by the widget tests; fixed (rows and `Wrap`) |
| 2026-12-16 | 3 | SQL: a mechanic with no history got response speed 1.0 | Fixed (`case when count(*) = 0`); regression check in 0006 test 14 |
| 2026-12-16 | 3 | Parallel test hung: the winner's transaction stayed open while losers waited | Fixed in `accept_race.mjs` (each connection finishes at once); stray PostgreSQL processes from crashed runs were stopped by PID |
| 2026-12-16 | 4 | Hosted project had only `profiles` and `sms_outbox` (0001, 0002), though this file said 0003 and 0004 were applied | Resolved: the connector sees the right project (ATG, the one in `env/dev.json`); 0003 to 0008 were missing and are now applied |
| 2026-12-16 | 4 | Widget tests found: duplicate keys on the start-code digits, `ref` read in `dispose`, header row overflow | Fixed (see `PHASE-04.md` section 8) |
| 2026-12-16 | 4 | On the real phone the ETA pill on the live map was cut to "ETA 5 mi…" (pill and `Spacer` shared the row 50/50) | Fixed in `live_job_map.dart` (pills take the space left of Fit); re-run on the phone shows "ETA 5 min · 1.9 km"; 298 tests still pass |
| 2026-12-16 | 5 | The Overpass fetch failed three times (busy public servers, a 25 s timeout that ignored the patience setting, one query too heavy) | Fixed: one query per kind, a doubling pause, a second server; the fourth run wrote 1,037 places |
| 2026-12-16 | 5 | Widget tests found two overflows: the emergency tile in a grid cell (29 px) and the voice-note row on a 360 px width (76 px) | Fixed (two-tile rows in `IntrinsicHeight`; `Wrap`); tests pass |
| 2026-12-17 | 6 | Widget tests found: the full-width Drive card pushed the "Won't start" chip off screen; `UnmountedRefException` from a notifier set in `dispose` | Fixed (compact Drive tile beside the vehicle chip; `ref.mounted` guard) |
| 2026-12-17 | 6 | Bot mode test: the bot stalled after "En route" (`await sub.cancel()` on a finished stream never completed under fake time) and stopped when the finished job left the active slot | Fixed (`unawaited(sub.cancel())`; a one-second grace before stopping on a missing request); the bot is now driven through two complete jobs in a test |
| 2026-12-17 | 6 | Mutation checks found two untested guards: the caller's identity after a refused bot step, and the "no user" guard in the crash RPCs | Tests strengthened; 19 of 19 and 16 of 17 caught (the survivor rounds the threshold, which the column type does anyway) |
| 2026-12-15 | 1 | While testing I sent sign-up requests to `atg.p1.check@gmail.com`; a confirmation email may have been attempted | No leftover rows (checked). Use obviously fake addresses from now on |
| 2026-12-21 | 7 | Release build failed in Android lint (`lintVital`, JDK 17); the Mechanic screen kept "Pending review" after the same person approved themselves as admin; the emulator process vanished four times | Lint: skipped in `android/build.gradle.kts` (open decision D8, D-082, L-048). Stale status: fixed with a test first (TC-P7-005). Emulator: restarted headless; environment only (TC-P7-008) |

## Deferred items
Things consciously pushed back (Later list, polish leftovers).

| Item | From phase | Reason | Revisit in |
|---|---|---|---|
| Add remaining vetted packages | 1 | Not needed yet | Phases 4 to 6 |
| `SimMover` | 1 | Built in Phase 4 | Done |
| Server-side OTP check | 1 | Simulated scope (L-004) | Later, optional |
| Integration tests (`integration_test/`) | 1 | Fake-backend flow tests cover Phases 1 and 2 | Phase 7 |
| Avatar upload screen (`avatars` bucket is ready) | 2 | Not needed for the demo flow (L-012) | Phase 7 polish |
| Public read of approved mechanics | 2 | Done in Phase 3 through `nearby_mechanics`, no table policy (D-020, D-028) | Done |
| Mini map behind the mechanic's incoming card | 3 | Mockup C has a map; the card shows the area as text (L-021) | Phase 7 polish |
| Move `ErrorCard` and `YouAreHere` to `lib/core/widgets` | 3 | Now about ten files import them from other features (D-038, D-050) | Phase 7 |
| Private `loc:{id}` channel with policies | 4 | Policies on a Supabase-owned schema need approval (D-045, L-022) | Phase 7, optional |
| Move the trip to the live GPS path on a real drive | 4 | Live branch is built, only the demo path was tested | Phase 7 |
| Status buttons for the mechanic (en route, arrived) and the start code screen | 3 | Built in Phase 4 | Done |
| `expired` request status | 3 | Unused; request stays open until the client cancels (D-032) | Optional |
| Draggable map pin | 2 | Tap-to-move is enough (D-022) | Optional |
| Re-check the three Phase 2 layout fixes on the phone | 2 | Found on the phone, fixed after the last build | Next device session |

## Session log
Newest first. One entry per session: date, phase, what changed, what is next.

| Date | Phase | Summary | Next |
|---|---|---|---|
| 2026-12-21 | 7a (finished) | Fixed "Signal lost" showing early and the Realtime echo (`self: true`), proved the quote-card accessibility report was not an app bug, confirmed the Online toggle, walked Garage, nearby map, Emergency, Fuel stations, History and Chat on the release APK, ran five failure drills, wrote `docs/QA_CHECKLIST.md`, saved the adb driver to `tools/adb_driver/`, 588 tests and both integration tests green, tagged `phase-7a-done` | Phase 8 chunk 8.1 |
| 2026-12-21 | 7a (partial) and Phase 8 kickoff | Ran the baseline (583 tests, analyze and format clean), wrote `integration_test/app_flow_test.dart` (happy path, escalation; pass on an emulator), got the release build working (lint skip), ran scenes 1 to 4 once and scene 5 to approval on the release APK, found and fixed the stale mechanic status (test first). Then the Phase 8 kickoff: plan copied to `docs/PHASE_8_PLAN.md`, old 7b renumbered to Phase 9, Phase 8 and 9 sections added to `BUILD_PLAN.md`. Committed in two commits and pushed **without** the `phase-7a-done` tag. Not done in 7a: `docs/QA_CHECKLIST.md`, most failure drills, the Online toggle re-check, the adb driver script in `tools/` (it was a scratch script and is gone), full close-out | Finish 7a, tag it, then Phase 8 chunk 8.1 |
| 2026-12-17 | 6 | Built the whole phase except item 6 (not requested). Crash part first (committed as `afe5b4c`): detector state machine with 30 tests written first, models and presets, sensors, contact alert, controller, settings with live graph and test mode, countdown, Drive tile, `0012` with 7 SQL sections. Then the Director: `0013` with a SQL test written first (registry, seed, bot chain, refusal of a non-simulated mechanic, fuel, reset, each scene run twice), mutation-checked to 19 of 19; `BotEngine`, `BotHost`, scenes and `SceneRunner`, Director sections, presenter checklist, demo accounts and `seed/demo_accounts.sql` (also run locally, twice); `docs/DEMO_SCRIPT.md`. 580 Dart tests pass, analyze and format clean, debug APK builds. Nothing applied to the hosted project and nothing run on the phone. | Human: set `DEMO_PASSWORD`, give the go-ahead to apply 0012 and 0013, run the seed, do the hand tests, capture the screenshots; then Phase 7 |
| 2026-12-21 | 6 (rehearsal) | With the S25+ unplugged, ran the whole rehearsal on two emulators against the hosted project: shake through the virtual accelerometer, scenes 1 to 5 twice each, and the two-device test with a person-style mechanic on emulator B. Found and fixed three bugs, tests first: (1) after Prepare/Reset the app kept the deleted open request, so holding SOS said "We cannot find that request" (`forgetResetData`, `DirectorEnvironment.dataWasReset`); (2) after Reset the app kept the old mechanic profile and documents, so Become a mechanic did not come back until a restart (same function now also refreshes the profile, mechanic and documents providers); (3) the swipe-to-accept pill shrank to its label in a loose column while the drag distance assumed the full card width, so a swipe could never reach the threshold (`SwipeToAccept` now fills its row; widget test added). 583 Dart tests pass, analyze and format clean. Database checked clean afterwards. Stopped both emulators. | Start Phase 7 |
| 2026-12-21 | 6 (phone) | Signed Priya Test out and created the four demo accounts from the Director on the S25+ (driving the phone with adb), ran `seed/demo_accounts.sql` through the connector (four accounts registered, two vehicles, Demo Garage approved in Baner), restarted the app and tapped Set up demo mechanics (14 online, 4 accounts). Reset on the phone 1.1 s (first), then 0.3 s; Prepare scene 3 1.3 s. Ran scene 3 once for real: simulated impact, countdown, SOS sent, contact alert in the SMS inbox with the map link, the bot drove the job, Reset removed 1 request, 1 emergency event, 1 crash event and 1 text. The real accelerometer read 1.00 g at rest; no real shake. Captured S-P6-01 to 06 | Human: real shake, scenes 1, 2, 4, 5 and each twice, two phones, Demo readiness table; then Phase 7 |
| 2026-12-21 | 6 (hosted) | Applied `0012_crash` and `0013_demo` to the hosted project (ATG, the project in `env/dev.json`) at the human's request. Checked: all 20 public tables have RLS (`demo_registry` has no policies by design; the advisor lists it as INFO); the five functions are security definer with an empty `search_path`, executable by `authenticated`, not by `anon`. Ran `0012_crash.test.sql` as written (ran to the end, nothing left). Did not run `0013_demo.test.sql` as written (see issues) and ran a smoke test instead: seed (14 bots), then two complete jobs (accept to review) each followed by `demo_reset`, which restored the bots, fuel rates and counts exactly (reset 0.007 s and 0.002 s on the database); a client was refused `demo_reset` and `demo_seed`. Afterwards: 2 users, 17 profiles, 5 requests, empty registry, petrol 104.50, as before. No phone is connected | Human: create the demo accounts from the Director, run the seed, hand tests, screenshots; then Phase 7 |
| 2026-12-16 | 5 | Built the whole phase. Showed the five chatbot flows for review first; the human approved them as drafted. SQL tests first for 0009 (7 checks) and 0010 (14 checks), both mutation-checked (8 of 10 with 2 equivalent; 15 of 15). Chatbot engine, screen and triage handoff; Emergency screen; the OpenStreetMap fetch tool (1,037 places bundled) and the fuel stations screen; fuel delivery with a server-priced fixed price and no quote; photo and voice note with an after-accept read rule; the Master data admin screen. Added `record` and `audioplayers`. 421 Dart tests pass (298 before), analyze and format clean, debug APK builds. Not applied to the hosted project, not run on the phone, live camera and microphone not run | Human: apply 0009, 0010 and the places seed, run the two SQL tests, confirm the emergency numbers, hand-test, take S-P5-01 to 06. Then Phase 6 |
| 2026-12-16 | 3 and 4 | Applied 0003 to 0008 and the seed to the hosted ATG project through the Supabase connector (human's request) and ran all six SQL test files there, each wrapped in a transaction that is forced to roll back so nothing was saved: 0003 (7 sections), 0004 (11), 0005 (9), 0006 (15 incl. 5b), 0007 (9), 0008 (12) all passed. Afterwards: 13 public tables, all with RLS; Realtime carries messages, payments, quotes, request_candidates, service_requests, sms_outbox; seed gives 14 simulated mechanics, 3 with fuel delivery, 3 within 5 km and 8 within 10 km of Baner Road (same as the local run). Security advisor: no anon findings; 27 warnings are the intended signed-in RPCs; leaked-password protection is off (Auth setting, left to the human). | Human: hand tests on the phone and a second device, screenshots, then Phase 5 |
| 2026-12-16 | 4 (hosted check) | Re-ran SQL tests 0005 to 0008 on the hosted project through the connector (the 14 seeded online mechanics set offline inside each rolled-back transaction; every file ran to the end; afterwards 14 online, no test users, requests still 2, 0 messages, quotes and payments). Restarted the emulator `atg_p4` (it had died), installed the debug build on both devices. Tried to create a throw-away mechanic login on the hosted project for the two-device run: the action was blocked, so I did not create one by another route. Ran the client side on the phone with the demo bot twice (SOS, accept, live view, chat message, cancel; TC-P4-016), found and fixed the clipped ETA pill, captured S-P4-01 and S-P4-03, stopped the emulator I had started. Left on the hosted project: two cancelled requests by Priya Test and one chat message on the first of them | Human: do the mechanic-side hand tests with a real approved mechanic (register through the wizard and approve as admin), then Phase 5 |
| 2026-12-16 | 4 | Built the whole phase. SQL tests first (they failed first), then 0007 and 0008 (21 checks pass locally, 9 mutations caught), `SimMover`, realtime broadcast, the client and mechanic job screens, chat, quote builder, simulated payment, review, PDF invoice, history with rebook, time warp. 298 Dart tests pass (238 before), analyze and format clean. Debug APK builds and opens on the phone (History shows a calm error because the hosted project lacks the migrations). Not run end to end on two devices. | Human: check the hosted project, apply 0003 to 0008 and the seed, run the four SQL tests, hand-test, take S-P4-01 to 08. Then Phase 5 |
| 2026-12-16 | 3 | Built the whole phase. SQL tests first (they failed first), then 0005 and 0006 (24 checks pass, 7 mutations caught, six-way parallel accept on PostgreSQL 17 gives one winner and fails without the row lock). Seed of 14 mechanics with coordinates checked on OpenStreetMap (three area centres moved). Nearby map, request builder, SOS, searching with escalation, mechanic incoming card, unlock after accept, demo bot and timer. 238 Dart tests pass (55 new), analyze and format clean. Not applied or run on the hosted project, not run on the phone | Human applies 0005, 0006 and the seed, runs the tests and hand tests; then Phase 4 |
| 2026-12-15 | 2 | Built the whole phase: migrations 0003 and 0004 with SQL tests (18 checks pass on a local PostgreSQL engine, mutation-checked), vehicles and garage, Home per mockup A, live map, mechanic wizard and status screens, admin queue and detail, official logo and launcher icon, profile links. 183 Dart tests pass, analyze and format clean. Debug build checked on the phone against the hosted project before the migrations: Home and map render, missing-table screens fail calmly; found and fixed three layout bugs. Not applied or run on the hosted project: migrations 0003 and 0004 | Human applies the migrations and runs the hand tests; then Phase 3 |
| 2026-12-15 | 1 | Built the whole phase: theme and glass kit, gallery, config and services, router, migrations 0001 and 0002 applied and SQL-tested, auth, inbox, profile, roles, map spike, demo menu. 117 tests pass, analyze and format clean. Profile APK installed on the demo phone; welcome and sign-up render correctly. Then, with "Confirm email" off and the phone unlocked: real sign-up, wrong code, real code, restart and `ping()` all pass on the phone; fixed a missed-Realtime-event bug in the inbox and a `GlassCard` width bug; measured the map (blur kept). Screenshots captured; phase note final. 118 tests pass | Start Phase 2 |
| 2026-12-15 | Planning | Feature map, DESIGN.md, CLAUDE.md, BUILD_PLAN.md, PROGRESS.md and blackbook kit created | Start Phase 1 |

## Demo readiness (updated from Phase 6)
| Scene | Works on one device | Works on two devices | Last rehearsed |
|---|---|---|---|
| 1 Flat tyre on Baner Road | Run twice on an emulator against the hosted project (SOS, bot accepts, live job, quote accepted, completed, UPI, 5 stars; Prepare 1.0 to 2.4 s) | Run once with a person as the mechanic (emulator B, see scene 1 note below) | 2026-12-21 |
| 2 Nobody accepts | Run twice on an emulator (searches, widens twice, options and highway helpline, left open on purpose, then Prepare and a fresh SOS; Cancel request) | Not run | 2026-12-21 |
| 3 Crash on the road | Run once on the S25+ and twice on an emulator (real sensor path, then Simulate impact; countdown, SOS and SMS; I am OK cancels) | Not run | 2026-12-21 |
| 4 Out of fuel | Run twice on an emulator (petrol 5 L, ₹572.50, bot, paid by UPI; receipts ATG-261221-1378 and -3008) | Not run | 2026-12-21 |
| 5 Mechanic onboarding | Run twice on an emulator (wizard with three documents and a selfie, admin approves, Online; Prepare then removes the role and Become a mechanic returns without a restart) | Not run | 2026-12-21 |

Two-physical-phone run: not done. Two-device run (2026-12-21, two emulators, hosted project): emulator A Demo Presenter with Bot mode off sent the SOS; emulator B (Demo Mechanic, Online) got the card live, accepted by swipe, Start driving, I've arrived (A showed Arrived and the start code), code entered, quote ₹450 sent (A received it live) and accepted on A, Mark job done, A paid by UPI (receipt ATG-261221-6231) and rated. Reset afterwards removed everything; the database was checked clean (0 requests, 0 crash events, presenter has no mechanic profile and roles are client and admin).
