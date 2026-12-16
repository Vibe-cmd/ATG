---
phase: 4
name: Live job, chat and billing
status: draft          # final after the human's hand tests and screenshots
dates: 2026-12-16 to 2026-12-16
maps_to_chapters: [3, 4, 5, 6]
---

# Phase 4 — Live job, chat and billing

## 1. Objective
Carry a job from "a mechanic accepted" to "paid, rated and in history". The client watches the mechanic's marker travel a street route with a falling ETA, reads out a four-digit start code, chats, answers a quote, pays (simulated), rates, and gets a PDF invoice. The mechanic drives, arrives, enters the code, sends the quote, finishes the job and sees the money land. As in Phase 3, the SQL tests were written before the functions.

## 2. What was built
| Module | Purpose | Main files |
|---|---|---|
| Chat and start code in SQL | `messages`, `send_message`, `mark_messages_read`, `verify_start_otp` with a 5-try lock, `save_mechanic_position` | `supabase/migrations/0007_messages_job.sql` |
| Billing in SQL | `quotes`, `payments`, `reviews`; `propose_quote`, `respond_quote`, `pay_request`, `submit_review`, `job_history`, `mechanic_earnings_today`; the new completed rule in `set_request_status` | `supabase/migrations/0008_billing.sql` |
| SQL tests (first) | 9 checks and 12 sections | `supabase/tests/0007_messages_job.test.sql`, `0008_billing.test.sql` |
| Simulated mover | `RouteWalker`, `etaMinutes`, `SimMover` (1 s ticks, time warp) | `lib/core/services/mover_service.dart` |
| Realtime | `RealtimeService` (broadcast channel, ref-counted, in-memory fake), shared `watchPostgres` helper | `lib/core/services/realtime_service.dart`, `realtime_watch.dart` |
| Job data layer | `JobRepository`, providers (messages, unread, quote, payment, history, earnings, time warp, job route) | `lib/core/services/job_repository.dart`, `job_providers.dart`, `lib/core/models/job_models.dart` |
| Trip broadcaster | Throttles to one broadcast every 2 s and one save every 15 s | `lib/features/mechanic/domain/trip_broadcaster.dart` |
| Shared widgets | Live map, chat pill with unread badge, review sheet, invoice pill, quote lines | `lib/core/widgets/` |
| Invoice | One-page A4 PDF with the table, total, payment line | `lib/core/utils/invoice.dart` |
| Client screens | Live job (map, ETA, mechanic, start code, quote, timeline, cancel), completed view, payment and receipt | `lib/features/requests/widgets/`, `lib/features/billing/` |
| Chat | One screen for both roles | `lib/features/chat/screens/chat_screen.dart` |
| Mechanic screens | Job screen (drive, arrive, code, quote status, finish), quote builder, earnings tile | `lib/features/mechanic/screens/` |
| History | List and detail for both sides, invoice, rebook | `lib/features/history/screens/` |
| Demo menu | Time warp x1, x5, x10 | `lib/features/demo/screens/demo_menu_screen.dart` |

## 3. How it works
Diagrams: `diagrams/live-location-sequence.mmd`, `job-lifecycle-activity.mmd`, `dfd-level-2-billing.mmd`, `request-state-machine.mmd`, `er-diagram.mmd`.

**Live location.** When the mechanic taps Start driving the status becomes `en_route`. In the demo profile the app asks the job router (OSRM, straight line if it fails) for a route from the simulated position to the client and `SimMover` walks it at 30 km/h (times the warp), one tick a second. `TripBroadcaster` sends `{role, lat, lng, speed, ts, eta_min, left_km}` on `loc:{request_id}` every 2 s and saves the last point to `mechanic_profiles` every 15 s. The client glides the marker between fixes and shows "Signal lost" if nothing arrives for 12 s. In the live profile the phone's GPS replaces the mover.

**Start code.** On arrival the client's screen shows the four digits (readable only by the client, D-029). The mechanic types them. `verify_start_otp` answers `{ok:true}` and moves the job to `in_service`, or `{ok:false, attempts_left}`; the fifth wrong code returns `locked_seconds: 60` and the function refuses until the lock has passed.

**Quote and payment.** The mechanic lists lines (label, quantity, price). The server totals them. The client accepts or declines; a decline lets the mechanic send a new quote. The job can be completed only when no quote exists or the quote is accepted. The client then pays: `PaymentService` waits briefly and returns a receipt number; `pay_request` records the quoted amount against it, once per job. A review updates the mechanic's average.

Rating update:
```
rating_avg = round((rating_avg * jobs_count + rating) / (jobs_count + 1), 1)
jobs_count = jobs_count + 1
```

## 4. Data changes
- Migrations: `0007_messages_job.sql`, `0008_billing.sql` (append-only; not yet applied on the hosted project).
- Tables: `messages`, `quotes`, `payments`, `reviews` (new, all with RLS); `request_start_codes` gains `attempts` and `locked_until`. The design total of 19 tables is unchanged; these four were already counted.
- RLS: messages readable by the request's client, the assigned mechanic and admin; quotes, payments and reviews by the parties of the request and admin. No direct writes; all four are written through RPCs.
- RPC functions: `send_message`, `mark_messages_read`, `verify_start_otp`, `save_mechanic_position`, `propose_quote`, `respond_quote`, `pay_request`, `submit_review`, `job_history`, `mechanic_earnings_today`; `set_request_status` is replaced (D-040).
- Realtime: `messages`, `quotes`, `payments` added to the publication. `loc:{request_id}` is a broadcast channel (D-045).
- Storage: none.

## 5. Screens
| Route | Purpose | Screenshot IDs |
|---|---|---|
| `/request/:id` | Client live job, then the completed view | S-P4-01, S-P4-02 |
| `/request/:id/chat`, `/m/job/:id/chat` | Chat | S-P4-03 |
| `/request/:id/pay` | Payment and receipt | S-P4-06 |
| `/m/job/:id` | Mechanic job screen | S-P4-04 |
| `/m/job/:id/quote` | Quote builder | S-P4-05 |
| `/history`, `/history/:id`, `/m/history`, `/m/history/:id` | History, detail, invoice, rebook | S-P4-07, S-P4-08 |
| `/demo` | Time warp | |

Differences from the mockups: the mockup's call and chat pills are two separate pills; the call pill is inside the mechanic card here. Amounts on the invoice read "Rs" (L-026). The history list has no filters.

## 6. Design decisions
D-039 wrong code is an answer, D-040 completed rule in 0008, D-041 one live quote, D-042 server-side payment amount, D-043 job route with fallback, D-044 mover ticks and ETA, D-045 public broadcast channel, D-046 demo trip start, D-047 invoice font, D-048 role-specific chat routes, D-049 lock countdown by ticks, D-050 shared widgets and `ErrorCard`.

## 7. Tests
| Test ID | What it proves | Result |
|---|---|---|
| TC-P4-001, 002 | 9 and 12 SQL checks, written before the migrations | Pass (local engine) |
| TC-P4-003 | Nine mutations of 0007 and 0008 are all caught | Pass |
| TC-P4-004 | Phase 3 SQL tests still pass | Pass (local engine) |
| TC-P4-005, 006 | 42 unit tests: walker, ETA, mover with time warp, broadcaster, models, invoice PDF text, quote rules | Pass |
| TC-P4-007 to 011 | 18 widget flows: mechanic job, client live job, chat, payment, review, history, rebook, earnings, time warp | Pass |
| TC-P4-012 | Whole suite, analyze, format | 298 tests pass (238 before) |
| TC-P4-013 | Hosted SQL run, 0005 to 0008 | Pass (no exception, nothing left behind) |
| TC-P4-014 | Two-device hand test | Not run (mechanic side) |
| TC-P4-016 | Client side on the real phone with the demo bot | Pass (partial) |
| TC-P4-015 | Debug build smoke test on the phone | Partial: app opens, History shows a calm error because 0008 is missing on the hosted project |

## 8. Issues and fixes
| Symptom | Cause | Fix |
|---|---|---|
| 0007 test: "The start code is four digits." | The test read the code after switching to the mechanic's role, who cannot read it (correct behaviour) | Read the code before switching role |
| 0008 test: "a receipt number was reused" | A test helper deleted every request, which cascaded to the first payment | Helper takes a `keep` flag |
| 0008 test: "jobs_count should be 11, is 12" | Earlier sections had reviewed the same mechanic | Reset the mechanic's stats at the start of the section |
| Invoice test could not find "Total Rs 351" | The PDF writes each word as its own text run | The test joins the runs before matching |
| Widget test: "Duplicate keys found" on the start-code card | All four digit boxes shared one key | Index the keys (`start-code-digit-0` to `-3`); caught by the first client test |
| Widget test: "Using ref when a widget is about to be unmounted" | The mechanic job screen read a provider in `dispose` | Keep the realtime service in a field |
| Header row overflowed by 10 px in tests | Pill plus status chip did not fit the test font | Chip is `Flexible`; same fix in three screens |
| Lock countdown never ended in a test | It compared against `DateTime.now()`, which fake time does not move | Count ticks instead (D-049) |
| Found, not fixed by me: hosted project has only `profiles` and `sms_outbox` although `PROGRESS.md` says 0003 and 0004 were applied | Unknown: different project, or the migrations were rolled back | Reported to the human |

## 9. References used
R-024 (pdf 3.13.1) and R-025 (printing 5.15.1), both Apache-2.0, added to `pubspec.yaml`.

## 10. Simulated parts and limitations
L-022 to L-029: public broadcast channel, simulated payment, simulated trip and foreground-only broadcasting, bots do not move or chat, "Rs" in the PDF, text-only chat without push, hosted SQL not run, earnings are not accounting.

## 11. Code excerpts worth quoting
| File and lines | Why it is worth showing |
|---|---|
| `supabase/migrations/0007_messages_job.sql`, `verify_start_otp` | A wrong code is returned, not raised, so the counter survives; the lock |
| `supabase/migrations/0008_billing.sql`, `pay_request` | The amount comes from the accepted quote; one payment per job |
| `lib/core/services/mover_service.dart`, `SimMover` | Tick-counted simulation that tests can drive with fake time |
| `lib/features/mechanic/domain/trip_broadcaster.dart` | Two rates (2 s, 15 s) from one stream |
| `lib/core/utils/invoice.dart` | PDF built from plain data, tested by reading its text |

## 12. Open items for the human
- The hosted project must have 0003 to 0008 (only 0001 and 0002 were there on 2026-12-16): apply them and the seed in order (`supabase/README.md`), run the four SQL tests, and record TC-P4-013.
- Hand tests and screenshots S-P4-01 to S-P4-08 (see `PROGRESS.md`).
- The `phase-4-done` tag marks the code; the repo is now pushed to https://github.com/Vibe-cmd/ATG.


## Update, 2026-12-16 (hosted run)
The hosted project only had 0001 and 0002, so 0003 to 0008 were applied (this also settles the open finding above: the connector sees the right project, the migrations were simply missing). `0007_messages_job.test.sql` (9 checks) and `0008_billing.test.sql` (12 sections) passed there. TC-P4-013 is Pass.
SQL result on the hosted ATG project: every test file ended with its checks passing (each run inside a transaction that was forced to roll back, so nothing was saved). Hand tests on the phone and a second device are still the human's.


## Update, 2026-12-16 (second hosted run and phone)
- SQL tests 0005, 0006, 0007 and 0008 were sent whole through the Supabase connector. The connector hides `raise notice`, so the proof is that no `FAIL:` exception was raised; each run was followed by a check that 14 mechanics were still online, no test users remained and no requests, messages, quotes or payments were added. The 14 seeded online mechanics were set offline inside each transaction (rolled back by the test's own `rollback`).
- The two-device test was not run: no approved real mechanic exists on the hosted project and creating a throw-away login there was not permitted in this session. What was run: the client on the real phone (SM-S936B) with Demo menu "Bot accepts" (TC-P4-016). It exposed one layout bug (ETA pill clipped on a 1080 px wide phone), fixed in `live_job_map.dart`.
- Still open for the human: the mechanic side (Start driving, arrived, start code and wrong codes, quote, mark done), then payment, review, invoice, history with a paid job, Rebook, and screenshots S-P4-02, 04 to 08.
