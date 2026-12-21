# ATG — Build Plan

The app is built in 9 phases, one chat per phase (a long phase may need a second chat, and each phase names a split point). A fresh chat has no memory of the last one, so everything it needs is in the repo: `CLAUDE.md` (rules), `PROGRESS.md` (state), `DESIGN.md` (what and why), and this file (tasks and prompts).

## How to run a phase
1. Open a new chat in the project folder (Claude Code) or a new project chat with the kit files attached.
2. Paste the phase's **initiation prompt** below. Nothing else is needed.
3. Test on your phone or emulator when it asks.
4. When it reports the close-out, check `PROGRESS.md` and the new blackbook note, capture the screenshots it lists, and commit.
5. Start the next phase in a new chat.

## Prompts for any phase
**Resume** (phase did not finish):
```
Read CLAUDE.md and PROGRESS.md. A previous session on Phase <N> did not finish. Check the repo against PROGRESS.md, fix any mismatch, then continue from "Next action". Do the same close-out when done.
```
**Fix** (something broke in a finished phase):
```
Read CLAUDE.md and PROGRESS.md. Phase <N> is marked done but <describe the problem>. Reproduce it first, add a failing test if possible, fix it, and log it under "Issues and fixes" in docs/blackbook/phase-notes/PHASE-<N>.md. Do not start new features.
```

## Close-out checklist (end of every phase)
1. Done-when checks pass. `flutter analyze`, `dart format .` and `flutter test` are clean.
2. `PROGRESS.md` updated: status, deviations, next action, blockers.
3. Blackbook: phase note written from `docs/blackbook/templates/phase-note.md`. Registers appended (references, decisions, test cases, screenshots, limitations). Diagram sources updated.
4. `DESIGN.md` updated if behaviour, schema or screens changed.
5. Commit with a `P<N>:` message and tag `phase-<N>-done`.
6. Tell the human: what works, what to test by hand, the screenshots to capture (exact filenames), and the next prompt.

---

## Phase 1 — Foundation, auth and roles
**Goal:** A themed app on the demo phone where a user can sign up, get a simulated OTP, log in and switch role.

**Build**
1. Flutter project `atg` (package `com.atg.anytimegarage`), root documents and `docs/` kit in place, `git init`, `env/dev.json` ignored. Add dependencies from `CLAUDE.md` after checking each on pub.dev; log them in `references.md`.
2. Glass Haven theme and tokens, bundled Plus Jakarta Sans, and the glass widget kit from `DESIGN.md` (`GlassCard`, `GlassPill`, `OrbBackground`, `SosButton`, `SwipeToAccept`, `QuickReplyChip`, `KvTile`, `AvatarBadge`, `PrimaryCta`, `StatusTimeline`, `reduceEffects` flag). A `/gallery` screen shows them.
3. `AppConfig` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SIM_PROFILE`), service interfaces with simulated implementations and Riverpod providers (see `DESIGN.md` section 6), go_router with the route list and a role redirect.
4. Supabase: `0001_core_enums.sql` (enums, `ping()`), `0002_profiles_auth.sql` (`profiles` with no foreign key to `auth.users`, sign-up trigger, `sms_outbox`, RLS). Turn off "Confirm email" in the dashboard (it tells you how).
5. Auth screens: welcome, sign-up, OTP, login, profile. `SimulatedOtpService` writes the code to `sms_outbox`; an SMS inbox screen and toast show it.
6. Role switch sheet (Mechanic mode appears in Phase 2, Admin only for admin accounts).
7. Map spike: `flutter_map` with tinted OSM tiles centred on Pune and a glass pill over it. Check it is smooth on the real phone. `/demo` menu v0: simulation profile and a position picker.

**Done when**
- The app runs on the demo phone with the Glass Haven look, and the map stays smooth (or the blur fallback is chosen and logged).
- Sign up, see the OTP in the inbox, verify, log in after a restart. A wrong code is rejected. `ping()` works.
- In `demo` profile the dialer is the fake one (unit test). SQL test: users cannot read each other's profile or SMS rows.

**Blackbook:** screenshots S-P1-01 gallery, 02 map, 03 sign-up, 04 OTP toast, 05 inbox, 06 role switch. Diagrams: architecture, use case, sign-up sequence. Decisions: Flutter, Supabase Realtime over Firebase, blur result.

**Split point:** after item 4 if the chat runs long.

**Initiation prompt**
```
Read CLAUDE.md, PROGRESS.md and DESIGN.md. We are starting Phase 1 — Foundation, auth and roles (BUILD_PLAN.md). Build only this phase, in the order listed. The UI must follow docs/design/style-3-glass-haven.html. Ask me for the Supabase URL and anon key at item 4 and tell me exactly which dashboard steps to do. Finish with the Close-out checklist.
```

---

## Phase 2 — Client home, garage and mechanic verification
**Goal:** Mockup A is real, vehicles are saved, and a mechanic can be verified by an admin.

**Build**
1. `0003_vehicles.sql` (one default per owner, RLS). Garage: list, add, edit, delete, set default. Insurance, PUC and service dates show as "expires in N days" chips (the digital glovebox).
2. Home screen matching mockup A: greeting and avatar, default-vehicle chip with area text and Live badge, SOS (hold 1.5 s), four-tile dock, chatbot bubble with static quick replies (made live in Phase 5). Area name comes from the nearest Pune locality in a static list.
3. Live map screen: position marker, recenter, address pill. `SimLocationService` supports drag and preset places; the live profile uses `geolocator` with permissions.
4. `0004_mechanics_admin.sql`: `mechanic_profiles`, `mechanic_documents`, `admin_actions`, buckets `mechanic-docs` and `avatars`, RPCs `admin_review_document` and `admin_set_verification`.
5. Mechanic onboarding wizard (details, specialities, radius, documents as dummy images, selfie) and a status screen (pending, rejected with reason, approved).
6. Admin mode: verification queue and detail with approve, reject and suspend. Mechanic mode appears in the role switch; the online toggle works only when approved. `supabase/README.md` gets the SQL to make an account admin.

**Done when**
- Home matches mockup A side by side. A saved default vehicle shows on Home; dragging the simulated position updates the area text.
- Submit as mechanic, approve as admin, go online. A rejected mechanic sees the reason and can resubmit.
- SQL tests: a mechanic cannot change their own `verification`; others cannot read `mechanic-docs`. Every admin action is in `admin_actions`.

**Blackbook:** S-P2-01 home, 02 garage with chips, 03 map, 04 onboarding, 05 admin queue, 06 approved. Diagrams: ER fragment, verification activity. Limitation: documents are dummy images.

**Split point:** after item 3.

**Initiation prompt**
```
Read CLAUDE.md, PROGRESS.md and DESIGN.md. We are starting Phase 2 — Client home, garage and mechanic verification (BUILD_PLAN.md). Build only this phase. Compare Home to docs/design/style-3-glass-haven.html panel A and list differences you chose to keep. Give me the SQL to make my account admin and the dashboard steps for storage. Finish with the Close-out checklist.
```

---

## Phase 3 — Nearby mechanics and request engine
**Goal:** The core loop: pick or broadcast to nearby mechanics, one accepts, and the client's data unlocks only then.

**Build**
1. `0005_nearby.sql`: `haversine_km`, `nearby_mechanics`. `supabase/seed/pune_seed.sql`: about 14 simulated mechanics across Pune (three offer fuel delivery) plus the mockup characters. Check each coordinate on the map and fix any that land in the wrong place.
2. `rankMechanics` (pure Dart, unit tested, matches the SQL score). Nearby mechanics screen matching mockup B plus speciality chips: avatar pins, "N verified nearby" pill, popup card, masked phone with a Call pill through `DialerService`, ETA from `RoutingService` with a straight-line fallback.
3. `0006_requests.sql`: `service_requests` (with the fuel and media columns), `request_candidates`, RPCs `create_request`, `accept_request` (atomic, sets `start_otp`, expires other candidates), `decline_request`, `escalate_request`, `cancel_request`, `set_request_status`, and a minimal `demo_bot_act`. Candidates see only the `card` data.
4. `price_estimator.dart` with demo ranges. Request builder (kind, problem, description, vehicle, location, estimate). SOS hold goes straight to broadcast.
5. Searching screen with radar animation and escalation countdown (90 s default): widen radius, then offer tow or helpline.
6. Mechanic dashboard matching mockup C's incoming state: online pill, Today pill (placeholder), request card with approximate data, estimate and **swipe to accept**. Registration, exact pin and phone unlock only after accept. A `/demo` button "Bot accepts" lets one device test everything.

**Done when**
- Client SOS, a mechanic card appears within 2 s, swipe accepts, the client sees accepted and the other mechanics' cards disappear.
- SQL tests (written before the RPCs): two simultaneous accepts give one winner; a candidate cannot read the request row or exact location; invalid transitions are rejected.
- With a short timer and no accept, the radius widens, then the tow or helpline offer appears. The map screen works with OSRM blocked.

**Blackbook:** S-P3-01 map with pins, 02 popup, 03 request builder, 04 searching, 05 mechanic card, 06 accepted. Diagrams: request sequence, state machine, DFD levels 0 and 1. Algorithm: ranking. Tests for atomic accept and privacy.

**Split point:** after item 2 (nearby mechanics done, request engine next).

**Initiation prompt**
```
Read CLAUDE.md, PROGRESS.md and DESIGN.md. We are starting Phase 3 — Nearby mechanics and request engine (BUILD_PLAN.md). This is the core of the app, so write the SQL tests before the RPCs. Build only this phase. Match mockup panels B and C, but keep client details hidden until accept as DESIGN.md section 2 says. Tell me which seed coordinates you changed. Finish with the Close-out checklist.
```

---

## Phase 4 — Live job, chat and billing
**Goal:** After accept, both sides see live movement, ETA, status, start OTP and chat; the job closes with a quote, simulated payment, PDF invoice, review and history.

**Build**
1. `0007_messages_job.sql`: `messages` (active requests only), `verify_start_otp`, tightened `set_request_status`.
2. `SimMover` (marker along a route polyline, speed with time warp, unit tested). Broadcast channel `loc:{request_id}` every 2 s; last mechanic point saved every 15 s.
3. Client live job screen: both markers, route, ETA pill, status timeline, start-OTP card, call and chat. Mechanic job screen: client's live pin, On the way, Arrived, enter OTP to start.
4. Chat with glass bubbles, realtime, unread badge, ticks.
5. `0008_billing.sql`: `quotes`, `payments`, `reviews`, RPCs `propose_quote`, `respond_quote`, `pay_request`, `submit_review` (updates `rating_avg` and `jobs_count`). `completed` requires an accepted quote when one exists.
6. Mechanic quote builder and complete. Client quote accept or reject, simulated payment screen (UPI, card, cash, fake processing, receipt number), review sheet, PDF invoice (`pdf` and `printing`).
7. History for both sides with detail, invoice and rebook. The mechanic's Today pill shows simulated earnings.

**Done when**
- The marker travels along a real street route with a falling ETA; the OTP works and a wrong code is rejected; chat arrives within 2 s and is blocked on completed requests. Time warp x5 visibly speeds the trip.
- A job completes end to end: payment, PDF with the right total, review updates the rating, history shows it on both sides, Rebook opens a prefilled request.
- SQL tests: only the request's parties can read quotes and payments; payment cannot be duplicated.

**Blackbook:** S-P4-01 tracking, 02 OTP card, 03 chat, 04 mechanic job, 05 quote, 06 payment, 07 invoice, 08 history. Diagrams: live-location sequence, job lifecycle activity, DFD level 2 for billing, ER extended. Limitation: payment simulated.

**Split point:** after item 4 (live job done, billing next).

**Initiation prompt**
```
Read CLAUDE.md, PROGRESS.md and DESIGN.md. We are starting Phase 4 — Live job, chat and billing (BUILD_PLAN.md). Build only this phase. Tell me how to test with two accounts on two devices (or an emulator plus phone). Payment is simulated behind PaymentService; do not add a gateway. Finish with the Close-out checklist.
```

---

## Phase 5 — Chatbot, emergency, fuel and media
**Goal:** The chatbot triages and hands off to a request, emergency tiles are safe, fuel stations come from OpenStreetMap, and fuel delivery and photo or voice notes work.

**Build**
1. Chatbot engine reading `assets/chatbot/flows.json` (won't start, flat tyre, out of fuel, accident, warning light), tags that build a triage note, and rules mapping tag combinations to a likely cause. Home bubble goes live and `/chatbot` opens full screen. The triage note is stored on the request and shown to the mechanic as chips. Calm, general guidance with a line that it does not replace professional help. Show me the flows for review.
2. `0009_emergency_places.sql`: `emergency_events`, `emergency_numbers` (112, 108, 100, 101, 1033), `places_cache`. Emergency screen with dial tiles through `DialerService` that log events, and the nearest hospital.
3. `tools/fetch_pune_places.dart` pulls fuel stations, chargers and hospitals from Overpass into `assets/data/pune_places.json` and `places_cache`. Fuel stations screen: list and map, filters (petrol, diesel, CNG, EV), distance, in-app route.
4. `0010_fuel_media.sql`: `fuel_prices` (demo rates), bucket `request-media`. Fuel delivery screen: fuel type, 2, 5 or 10 litres, price from litres, rate and delivery fee. It routes only to mechanics with `offers_fuel_delivery`, follows the same lifecycle with a fixed price. Admin screen to edit fuel prices and emergency numbers.
5. Request builder: attach a photo and record a voice note, uploaded to `request-media`, visible to the mechanic only after accept. The chatbot's "Out of fuel" opens fuel delivery.

**Done when**
- "Won't start" then "Clicks, no crank" creates a request that shows "Likely dead battery" to the mechanic. Chatbot unit tests cover every path.
- Ambulance in demo mode shows the fake call sheet and logs an event, with no real dial. Fuel stations still load with the network off.
- A fuel order flows through accept, tracking, payment and history, and an admin rate change changes the next price. Photo and voice note show after accept only.

**Blackbook:** S-P5-01 chatbot, 02 triage end, 03 emergency, 04 fuel stations, 05 fuel delivery, 06 media. Diagram: chatbot flow. References: Overpass API, OSM licence (attribution). Limitations: fuel delivery and rates are simulated.

**Split point:** after item 3.

**Initiation prompt**
```
Read CLAUDE.md, PROGRESS.md and DESIGN.md. We are starting Phase 5 — Chatbot, emergency, fuel and media (BUILD_PLAN.md). Build only this phase. Label fuel rates as demo values and show me the chatbot flows for review before wiring them in. Finish with the Close-out checklist.
```

---

## Phase 6 — Crash detection and Demo Director
**Goal:** Configurable crash detection, and a Demo Director that runs five repeatable scenes on one device or two.

> **Numbering (updated 2026-12-17):** `0011` was used in Phase 5 for a revoke, so the files below are `0012_crash.sql`, `0013_demo.sql` and (not built) `0014_admin_stats.sql`. Item 6 was not requested and was not built.

**Build**
1. `0011_crash.sql`: `crash_settings`, `crash_events`, RLS. `crash_detector.dart` state machine (`idle`, `candidate`, `confirming`, `countdown`, `sos_sent`, `cancelled`) with tests first: a hard impact then stillness triggers; a drop without stillness or a weak shake does not; the driving gate blocks at low speed.
2. `AccelerometerCrashSensor` and `SimulatedImpactSensor`. Settings screen: presets (low, medium, high, custom, demo), threshold, stillness seconds, countdown seconds, require-driving and minimum speed, alert contact, auto-open SOS, enable. Live accelerometer graph with a threshold line and a test mode that sends nothing. Drive mode toggle on Home.
3. Countdown screen with large cancel, haptics and sound. On trigger: SOS request (accident), `emergency_events` (source `crash_detect`), `crash_events`, and the trusted-contact SMS with a location link in the simulated inbox. The same alert fires on a normal SOS when enabled.
4. `0012_demo.sql`: `demo_seed`, `demo_reset` (admin only), full `demo_bot_act` (simulated mechanics only). `BotEngine` drives a bot through accept, en route, arrived, start, quote and complete with configurable delays.
5. Demo Director at `/demo` (long-press the logo): environment (profile, position, time warp, escalation timer, reset), bots, triggers (impact, force no-accept, fake SMS), presenter checklist, and five scenes: Flat tyre on Baner Road, Nobody accepts, Crash on the road, Out of fuel, Mechanic onboarding. Demo accounts: `demo_client`, `demo_mechanic`, `demo_admin` and one presenter account holding all three roles. Write `docs/DEMO_SCRIPT.md` with narration, tap steps, two-device setup and a failure-recovery table.
6. Last, only if time remains: `0013_admin_stats.sql` with `admin_stats(days)`, about 150 seeded historical requests, and admin analytics with requests per day, problem types and a hotspot heatmap. If time is short this moves to the Later list.

**Done when**
- Demo preset: a firm shake or the Director button starts the countdown; cancel stops it; waiting sends the SOS and the SMS appears in the inbox. Settings persist. State machine tests pass. The real sensor is tested on the phone and the notes say honestly what it can and cannot do.
- Each scene runs start to finish in bot mode on one device with no manual database edits, twice in a row. Reset takes under 10 seconds. Two-device mode works. `demo_bot_act` refuses a non-simulated mechanic (SQL test).

**Blackbook:** S-P6-01 settings, 02 live graph, 03 countdown, 04 SMS in inbox, 05 director, 06 scenes, 07 analytics if built. Diagram: crash state machine. Limitations: crash detection is a foreground heuristic, bots exist only for the demo.

**Split point:** after item 3 (crash done), then the Director in a second chat.

**Initiation prompt**
```
Read CLAUDE.md, PROGRESS.md and DESIGN.md. We are starting Phase 6 — Crash detection and Demo Director (BUILD_PLAN.md). Build only this phase, state machine tests first. Run every scene twice in a row to prove reset works, and write docs/DEMO_SCRIPT.md. Do item 6 only if I say so. Finish with the Close-out checklist.
```

---

## Phase 7 — Testing and release
**Goal:** A tested build: integration tests, a QA checklist, failure drills and a release APK that launches. (Tag `phase-7a-done`; the old 7b is now Phase 9.)

**7a — Testing and release (one chat)**
1. Run `flutter analyze`, `dart format .`, `flutter test`, and the integration tests (happy path, escalation).
2. Write and run `docs/QA_CHECKLIST.md` covering every Must and Should feature, role switch, two devices, permissions, and low or no internet. Rows that need the Director or the rehearsals are marked "deferred to 8.final" with that reason.
3. Failure drills: network off, OSRM blocked, Supabase slow, permission denied, app killed mid-job. Fix whatever breaks the demo.
4. Build the release APK once and check that it installs and launches. The three rehearsal laps, the backup screen recordings and the rehearsal APK **moved to 8.final** (decision D6, `docs/PHASE_8_PLAN.md`): they drive the in-app Director, which Phase 8 removes.
5. Finalise `test-cases.md` with real results and `limitations.md`. Save the adb driver script in `tools/` with a short README. Record the JDK 17 `lintVital` workaround as an open decision (D8).

**Done when:** no failing tests, QA ticked or deferred with a reason, the release APK launches, tag `phase-7a-done` set.

```
Read CLAUDE.md, PROGRESS.md and DESIGN.md. We are starting Phase 7a — Testing and release (BUILD_PLAN.md). Do not add features. Report every failure honestly in test-cases.md, fix what blocks the demo, and list what you left. Finish with the Close-out checklist.
```

---

## Phase 8 — Typed-text chatbot and a separate demo console
**Goal:** A chatbot that understands typed text (still no LLM), and the demo tools moved out of the app into a separate HTML console, so the app looks like a product and the demo stays repeatable. Full plan, reasoning, targets and approved decisions: `docs/PHASE_8_PLAN.md`.

> **Order (D7):** Part A (chatbot) first, then Part B (separation), then 8.final. Part A needs no approvals. Part B's schema change (`demo_control`, migration `0014`) was approved at kickoff (D1).

**Part A — a chatbot that understands typed text**
1. **8.1 Core, lexicon and evaluation harness (tests first).** Pure-Dart pipeline in `lib/features/chatbot/domain/`: normalise, tokenise, small own stemmer, typo tolerance by edit distance (own code, no package), phrase and synonym lexicon in JSON, negation, weighted keyword scoring with three bands (act, confirm with chips, fall back with one clarifying question), slot extraction. A small Hinglish keyword set (D3). Data in `assets/chatbot/` (lexicon, intents). Labelled corpus of 300+ utterances and `tools/chatbot_eval.dart` (accuracy and confusion matrix). **Pause: show the lexicon and intents to the human before 8.2.**
2. **8.2 Dialogue, FAQ, safety and context.** Safety layer runs first (injury, fire, engine smoke, accident, "can't breathe", alone at night) and opens Emergency; 100% recall on its phrase set. Dialogue manager (context, only missing slots, corrections, back, start over, yes/no/maybe). Small talk and honesty ("are you human?" says it is a rule-based assistant). FAQ of about 40 entries, each with a chip that opens the right screen. App awareness (name, default vehicle, area, active request, last job). Actions (prefilled request, fuel delivery, stations, emergency, garage, history, crash settings, nearby mechanics). Richer triage with new keys only in the same `triage_note` jsonb (no schema change).
3. **8.3 Chat UI, Home, request handoff and the numbers.** Text composer, context chips under every bot message, typing indicator (off under reduce motion), timestamps, "Was this helpful?", seeded phrasing variants, last conversation kept locally; typing in the Home bubble opens the full chat. About 25 golden transcripts. Corpus tuning. **Pause: show the evaluation numbers to the human before Part B.**

**Targets (the stopping rule):** 90% or better top-1 on in-scope phrases, 100% on safety, 95% of out-of-scope phrases land on fallback, reply under 50 ms.

**Part B — the app and the demo tool separated**
4. **8.4 App-side removal, wording, About, `DEV_TOOLS`.** Remove `/demo`, `/demo/checklist`, the Profile "Demo menu" row, the logo long-press, `BotHost`, the Director sections, scenes, presenter checklist and demo sign-in; tap-the-map-to-move, "Bot accepts" and the time-warp picker. `/gallery`, `/map/spike` and the frame-stats pill only behind a `DEV_TOOLS` define, absent from release. Neutral wording replaces "Demo mode", "Demo payment", "Demo rates", the "Demo" inbox chip and the "Demo" crash preset label (D2); the inbox reads as Notifications. One "About ATG" screen says plainly that this is a diploma prototype with simulated payment, SMS and calls. A test fails the build if demo wording or demo routes return to user-facing screens. The sandbox never dials.
5. **8.5 `0014_demo_control.sql` and the app subscription.** Table `demo_control`, one row per user (simulated position, time warp, escalation seconds, force no-accept, impact counter): the owner reads it, only an admin RPC writes it, it joins Realtime; the app watches its own row in sandbox only. SQL test first (control rows, reset twice, refusal for non-admins). Apply to the hosted project only when the human asks.
6. **8.6 Console shell, pre-flight and live controls.** `tools/demo-console/`: HTML page, plain JS and a Node helper that serves it on localhost and reads the URL and anon key from `env/dev.json`. No service-role key, no library. Pre-flight (project reachable, migrations, accounts, bots online, last reset time against the 10 s target), cast, per-device live controls (Pune area presets or coordinates, time warp, escalation timer, impact, force no-accept, fake text), and a log of every action.
7. **8.7 Bot port, scenarios and the world seed.** **First prove** that the Realtime Broadcast REST endpoint reaches the public `loc:{request_id}` channel with the app's exact event name and payload, and how it behaves against the client's "Signal lost" timeout. Only then port `BotEngine` to JS inside the Node helper (speed presets fast, slow, decline, silent; manual step buttons). Five scenes as cards with narration and next-step cues, prepare, reset and clean-check buttons. `demo_seed_world`: about 6 clients with vehicles (some with expiring insurance or PUC), 3 to 6 past jobs each with quotes, payments, reviews and chat, 3 approved mechanics, one pending application, one admin; realistic fictional personas replace the four demo accounts (D5); rows backdated and tagged in `demo_registry` so Reset removes and restores them. If the REST broadcast does not work, stop and ask before vendoring any library.
8. **8.8 Rewrite `docs/DEMO_SCRIPT.md`** around the console, with a one-device fallback.
9. **8.final Carried over from 7a (D6).** Rebuild and install the release APK; run all five scenes three times driven from the console (alternate Simulate impact and the virtual accelerometer in scene 3); log each lap and reset time (TC-P8-xxx); save backup `adb shell screenrecord` clips outside the repo; tick the QA rows marked "deferred to 8.final"; re-point the adb driver script at the console. Settle D8 (JDK 21 or keep the workaround) before this step.

**Done when:** the Part A targets are met and shown; the app has no demo UI or demo wording in release; the console runs every scene from a clean reset on one device and on two; three clean rehearsal laps are logged; the backup recording exists outside the repo; tests (Dart, Node, SQL), analyze and format are green.

**Blackbook:** chatbot evaluation numbers (confusion matrix); screenshots S-P8-xx for the chat, the About screen and the console (replacing S-P6-05 and S-P6-06); diagrams: NLU pipeline, control-channel sequence, console architecture. Limitations: the console depends on the laptop and venue network; the chatbot is rule-based and understands only what `assets/chatbot/` contains.

**Split points:** after 8.3 (Part A done), after 8.5, then 8.6 to 8.final.

**Initiation prompt**
```
Read CLAUDE.md, PROGRESS.md, DESIGN.md, BUILD_PLAN.md and docs/PHASE_8_PLAN.md. We are starting Phase 8 (BUILD_PLAN.md) after phase-7a-done. Build the chunk named in PROGRESS.md "Next action", tests first. Pause for review after 8.1 (lexicon and intents) and after 8.3 (evaluation numbers). In 8.7 prove the REST broadcast against the loc channel before porting the rest of the bot. No LLM, no new dependency without asking. Finish each chunk with the Close-out checklist.
```

---

## Phase 9 — Blackbook assembly
**Goal:** The blackbook draft, built from the notes, registers, diagrams, code and test results. (This was 7b.)

1. You provide your college format and the human-only items in `requirements.html`. Without a format, the default outline in `docs/blackbook/BLACKBOOK_PLAN.md` is used.
2. Render the diagram sources to images.
3. Build the chapters one at a time from phase notes, registers, diagrams, code and test results, including the Phase 8 chatbot evaluation numbers and the rehearsal log. Research the literature survey fresh and mark every claim about other products TO VERIFY.
4. Place screenshots by ID (console screenshots in place of the Director ones), list any missing, and produce the final Word or PDF with an open-items list.

**Done when:** every chapter traces to notes or code, no invented results, references numbered, screenshots placed or listed as missing.

```
Read CLAUDE.md, PROGRESS.md and docs/blackbook/BLACKBOOK_PLAN.md. We are starting Phase 9 — Blackbook assembly. My college format is: <paste or attach>. Write only from the notes, registers and code; mark anything you cannot support as TO VERIFY; build one chapter at a time and show me each before the next.
```
