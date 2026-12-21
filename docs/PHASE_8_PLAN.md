# Phase 8 plan: typed-text chatbot and a separate demo console (old 7b becomes Phase 9)

## Where things stand (from the 7a chat's own plan)
- 7a is done but uncommitted so far: integration tests (happy path, escalation) pass on the emulator, the `integration_test` dev dependency is added, and baseline is 583 tests with analyze and format clean.
- The release build was broken by Android lint on JDK 17. 7a fixed it by skipping `lintVital` in `android/build.gradle.kts`. The release APK builds at 65.9 MB.
- 7a found and fixed a real bug: after approving yourself as admin, the Mechanic screen kept "Pending review". Test first, then a refresh in the role sheet.
- 7a rehearsed scenes 1 to 4 once on the release build. Scene 5 reached Online, but the toggle tap needs a re-check.
- Still on 7a's list: full suite and rebuild, `docs/QA_CHECKLIST.md`, failure drills, three laps of five scenes, backup screen recordings, four small fixes, test-cases, close-out `phase-7a-done`.
- Cut from 7a and moved to the end of Phase 8: the three laps, the backup recordings and installing the rebuilt APK for rehearsal. They drive the in-app Director, which Part B removes, so doing them now means doing them twice.
- Stays in 7a: the full suite, the QA checklist, failure drills, the four small fixes, honest test-cases, the scene 5 Online re-check, and the commit and tag. QA rows that depend on the Director or rehearsals are marked "deferred to 8.final" with that reason.
- The small fixes: reset took 6.9 s once, a "Signal lost" chip while the bot drives, the inbox badge staying "new", the quote card accessibility label. The inbox one moves to 8.4 if it grows, because Part B rebuilds the inbox as Notifications.
- 7a's adb driver script should be saved in `tools/` with a short README, not left in a scratch folder. Phase 8 re-points it from Director taps to console calls.
- Old 7b (blackbook) becomes Phase 9. Phase 7 stays "Testing and release" with tag `phase-7a-done`. Renumbering touches BUILD_PLAN, PROGRESS, DESIGN section 7, CLAUDE.md, BLACKBOOK_PLAN and requirements.html. It happens at Phase 8 kickoff.
- Phase 8 starts after `phase-7a-done`, so its work does not mix with the uncommitted 7a changes.
- Recommended order: Part A (chatbot), then Part B (separation), then 8.final. A needs no approvals. B needs a schema approval and its scenarios can then include the new chatbot.

## Part A: a chatbot that understands typed text (still no LLM)
- Today: a tap-only tree (5 flows, 28 tags, 18 rules) that ends in a `TriageNote`. Keep the engine API and the triage contract. Add a layer on top.
- Pipeline, pure Dart, deterministic, offline, each stage unit tested: normalise (case, punctuation, "heeelp"), tokenise, small own stemmer, typo tolerance by edit distance against the vocabulary (own code, no package).
- Phrase and synonym lexicon in JSON ("won't turn over", "not cranking", "battery died"). Negation ("not out of fuel", "no smoke").
- Weighted keyword scoring per intent with three bands: act, confirm with chips ("Did you mean a flat tyre?"), or fall back with one clarifying question.
- Slot extraction: problem, symptoms (sound, smell, light, smoke), fuel type, urgency, on a highway, who is with you.
- Safety layer runs first. Injury, fire, smoke from the engine, accident, "can't breathe", alone at night. It overrides everything and opens Emergency. Needs 100% recall on its phrase set.
- Dialogue manager: remembers context, asks only for missing slots, handles corrections ("no, diesel"), back, start over, "I don't know", yes/no/maybe.
- Small talk and honesty: greetings, thanks, "are you human?" answers that it is a rule-based assistant.
- FAQ of about 40 entries (hold SOS, start code, who sees my location, cancel, pay, add a vehicle), each with a chip that opens the right screen.
- App awareness: name, default vehicle and fuel, area, an active request, last job. "You have a request in progress, open it?"
- Actions: prefilled request, fuel delivery, fuel stations, emergency, garage, history, crash settings, nearby mechanics.
- Richer triage: top cause plus a second possible cause, safe self-checks, "stop and call a mechanic if..." lines. Same `triage_note` jsonb with new keys only, so no schema change.
- Chat feel: text composer, context chips under every bot message, typing indicator with a short length-based delay (off under reduce motion), timestamps, "Was this helpful?", seeded phrasing variants so tests stay stable, last conversation kept locally. Typing in the Home bubble opens the full chat.
- Data lives in `assets/chatbot/`: lexicon, intents, faq, smalltalk, plus the existing `flows.json`.
- Labelled corpus of 300+ utterances (typos, noise, out-of-scope) and `tools/chatbot_eval.dart` that prints accuracy and a confusion matrix. About 25 scripted conversations as golden transcripts.
- Targets: 90% or better top-1 on in-scope phrases, 100% on safety, 95% of out-of-scope phrases land on fallback instead of a wrong answer, reply under 50 ms.
- You supply 50 to 100 phrases the way real drivers type, and review wording before I wire it in, as in Phase 5.
- Guardrails: no LLM, no embeddings, no network, no new dependency. Advice stays general and says it does not replace professional help.
- Chunks: 8.1 core, lexicon and eval harness (tests first). 8.2 dialogue, FAQ, safety and context. 8.3 chat UI, Home, request handoff, corpus tuning and the numbers for the blackbook.

## Part B: the app and the demo tool separated
- Principle: the app is the product, the HTML console is the stage hand. The app shows no demo UI and no demo wording. Simulated GPS, SMS, payment, dialer and impact stay underneath because the indoor demo needs them. The safety rule stays: sandbox never dials.
- Leaves the app: `/demo`, `/demo/checklist`, the Profile "Demo menu" row, the long-press on the logo, `BotHost`, the Director sections, scenes, presenter checklist and demo sign-in.
- Debug-only behind a `DEV_TOOLS` define and absent from release: `/gallery`, `/map/spike`, the frame-stats pill.
- Also removed: tap-the-map-to-move, "Bot accepts", the time-warp picker.
- Wording replaced by neutral text: "Demo mode" on OTP, "Demo payment", the "Demo rates" chip, the "Demo" inbox chip, "demo values" on the admin screen, the crash preset label "Demo". The inbox reads as Notifications and the OTP banner looks like one.
- One "About ATG" screen says plainly that this is a diploma prototype with simulated payment, SMS and calls. Wording is a decision for you (D2).
- Control channel: new table `demo_control`, one row per user (simulated position, time warp, escalation seconds, force no-accept, impact counter). The owner reads it, only an admin RPC writes it, and it joins Realtime. The app watches its own row in sandbox only and ignores it in live. Two phones means two rows. This is a schema change, so it needs your approval (D1). Migration number 0014 is free.
- Console lives in `tools/demo-console/`: an HTML page, plain JS, scenario JSON and a Node helper that serves the page on localhost, fills in the URL and anon key from `env/dev.json`, and runs the bot. Node 26 is already installed and has `fetch`.
- No service-role key anywhere. The console signs in as the admin persona and calls the existing admin-only RPCs (`demo_seed`, `demo_reset`, `demo_bot_act`) plus the new ones. Plain fetch and polling, no library.
- Console sections: pre-flight (project reachable, migrations, accounts, bots online, and the last reset time shown against the 10 s target, since 7a saw 6.9 s once), cast (personas and how to sign in), five scenes as cards with narration and next-step cues (DEMO_SCRIPT moves in) and prepare, reset and clean-check buttons, per-device live controls (Pune area presets or coordinates, time warp, escalation timer, impact, force no-accept, fake text), and a log of every action.
- The bot becomes a JS port of `BotEngine` that runs inside the Node helper, not the browser tab, so a backgrounded or throttled tab cannot stall it. It plays the mechanic with speed and behaviour presets (fast, slow, decline, silent) and manual step buttons. The helper must keep running while a bot is active, and the page shows whether it is.
- Live marker: today the bot's trip is broadcast on `loc:{request_id}` from inside the app. The helper sends the same event and payload to Supabase's Realtime Broadcast REST endpoint (`/realtime/v1/api/broadcast`; the Supabase docs confirm it exists) every 2 s, plus `save_mechanic_position` every 15 s. That keeps "no library" true.
- Not yet checked: that the REST call reaches our public `loc:` channel (D-045) with the app's exact event name and payload, and how it behaves against the client's "Signal lost" timeout, the chip 7a saw while the bot drives. 8.7 proves this first, before the rest of the bot is ported.
- Existing-users world: `demo_seed_world` seeds about 6 clients with vehicles (some with expiring insurance or PUC so glovebox chips show), 3 to 6 past completed jobs each with quotes, payments, reviews and chat, 3 approved mechanics with believable ratings, one pending application for the admin queue and one admin.
- Rows are backdated and tagged in `demo_registry`, so reset removes and restores them. Names and emails are fictional, on a domain Supabase accepts. No real people.
- Tests first. SQL for 0014: control rows, world seed, reset twice, refusal for non-admins. Node for bot logic and the scenario runner. Dart for the control row driving position and warp, plus a test that fails the build if demo wording or demo routes return to user-facing screens.
- Chunks: 8.4 app-side removal, wording, About, `DEV_TOOLS`. 8.5 0014, control channel, app subscription. 8.6 console shell, pre-flight, live controls. 8.7 bot port, scenarios, world seed. 8.8 rewrite DEMO_SCRIPT.

## Close-out and Phase 9
- 8.final is the carried-over 7a work: rebuild and install the release APK, run all five scenes three times driven from the console (alternate Simulate impact and the virtual accelerometer in scene 3), log each lap and reset time, save backup `adb shell screenrecord` clips outside the repo, tick the deferred QA rows, and re-point the adb driver script.
- Add a rehearsal log (TC-P8-xxx) with real results, including any glitch.
- Usual close-out: PROGRESS, phase note, registers, DESIGN sections 3 and 6, supabase README, tag `phase-8-done`.
- New diagrams: NLU pipeline, control-channel sequence, console architecture.
- Phase 9 is the old 7b with the same content. It gains the chatbot evaluation numbers, the new diagrams, and console screenshots in place of the Director ones (S-P6-05, S-P6-06).

## Decisions I need from you
- D1: approve the `demo_control` table and migration 0014.
- D2: wording for payment and OTP in the app. Neutral text plus the About screen is my recommendation.
- D3: include a small Hinglish keyword set ("gaadi start nahi ho rahi", "petrol khatam")? It is typed-input understanding, not a translated UI, but it goes beyond the current scope.
- D4: should the seeded history also build admin analytics (the unbuilt Phase 6 item 6)? Default is no.
- D5: replace the four demo accounts with realistic personas, or keep and rename them.
- D6: confirm that 7a's three laps, backup recordings and rehearsal APK move to the end of Phase 8 (the message below tells the 7a chat).
- D7: confirm the order, chatbot first.
- D8: the release build skips Android `lintVital` because of JDK 17. Install JDK 21 and drop the workaround (my recommendation if it is easy), or keep it and log it as a limitation. Decide before 8.final.

## Risks
- Scope creep on "10x better". The eval targets above are the stopping rule.
- A chatbot that overreaches. Everything it says traces to a table in `assets/chatbot/`.
- The console depends on the laptop and venue network. Keep a one-device fallback and note it in the script.
- The bot's live marker depends on the REST broadcast working against our channel. If it does not, the fallback is vendoring `supabase-js` (MIT) for a WebSocket client, which needs your approval as a new dependency.

## Message to paste into the 7a chat
```
Change of plan for Phase 7a. Phase 8 will replace the in-app Demo Director with a separate console, so do not run the three rehearsal laps, do not record the backup screen recordings, and do not rebuild the release APK for rehearsal. Those move to the end of Phase 8. Do the rest: full suite, analyze and format, docs/QA_CHECKLIST.md (mark rows that need the Director or rehearsals as "deferred to 8.final" with that reason), the failure drills, the four small fixes (reset time, Signal lost chip, inbox badge, quote card label), the scene 5 Online toggle re-check, honest test-cases, limitations and decisions. Save your adb driver script in tools/ with a short README. Then commit P7a:, tag phase-7a-done, and list what you left. Record the JDK 17 lintVital workaround as an open decision.
```

## Phase 8 initiation prompt (for the new chat)
Edit any line you disagree with. The D1 line is your approval of the new table, so remove it if you do not approve.
```
Read CLAUDE.md, PROGRESS.md, DESIGN.md and BUILD_PLAN.md. We are starting Phase 8 after phase-7a-done. The plan is in C:\Users\shind\.claude\plans\93ac4046-4574-40f4-9230-57ba0c9ec56d-drafts\plan-for-review.md. First copy it to docs/PHASE_8_PLAN.md so it lives in the repo, then do the kickoff: renumber the old 7b to Phase 9 in BUILD_PLAN.md, PROGRESS.md, DESIGN.md section 7, CLAUDE.md, docs/blackbook/BLACKBOOK_PLAN.md and requirements.html, and add Phase 8 and Phase 9 sections to BUILD_PLAN.md in the same format as the others. Show me the kickoff diff before building.

Decisions: D1 approved (demo_control table, migration 0014). D2 neutral wording plus an About ATG screen. D3 include a small Hinglish keyword set. D4 no admin analytics. D5 replace the four demo accounts with realistic fictional personas. D6 and D7 as planned: chatbot first, rehearsals at the end. D8 install JDK 21 if it is easy.

Build Part A, then Part B, in the chunks the plan lists, tests first. Pause for my review after 8.1 (show me the lexicon and intents) and after 8.3 (show me the evaluation numbers). In 8.7 prove the REST broadcast against the loc channel before porting the rest of the bot. No LLM, no new dependency without asking. Finish each chunk with the Close-out checklist.
```

## Decisions recorded at kickoff (2026-12-21)
- D1 approved: the `demo_control` table and migration 0014.
- D2: neutral wording in the app plus an About ATG screen.
- D3: include a small Hinglish keyword set in the chatbot lexicon.
- D4: no admin analytics; the seeded history is for the existing-users world only.
- D5: replace the four demo accounts with realistic fictional personas.
- D6: 7a's three rehearsal laps, backup recordings and rehearsal APK move to 8.final.
- D7: order is chatbot first (Part A), then separation (Part B), then 8.final.
- D8: install JDK 21 and drop the `lintVital` workaround if that is easy; otherwise keep it and log a limitation. Decide before 8.final.
- Review pauses: after 8.1 (lexicon and intents) and after 8.3 (evaluation numbers). In 8.7 the REST broadcast to the `loc:` channel is proved before the rest of the bot is ported. No LLM, and no new dependency without asking.
