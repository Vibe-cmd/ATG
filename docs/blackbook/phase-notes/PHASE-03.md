---
phase: 3
name: Nearby mechanics and request engine
status: draft          # final after the human's hand tests and screenshots
dates: 2026-12-16 to 2026-12-16
maps_to_chapters: [3, 4, 5, 6]
---

# Phase 3 — Nearby mechanics and request engine

## 1. Objective
Deliver the core of the app: a driver sends an SOS or books a mechanic, nearby verified mechanics see an approximate card, the first to swipe wins, and only then do names, phone, registration and exact location unlock. The core job is "a verified mechanic accepted and is on the way in under a minute". The SQL tests were written before the functions because the accept rule is the one thing that must never be wrong.

## 2. What was built
| Module | Purpose | Main files |
|---|---|---|
| Distance and ranking in SQL | `haversine_km`, `nearby_mechanics` (score = 0.45 proximity + 0.25 rating + 0.20 speciality + 0.10 response speed) | `supabase/migrations/0005_nearby.sql` |
| Request engine in SQL | `service_requests`, `request_candidates`, `request_start_codes`; RPCs create, accept, decline, escalate, cancel, set status, `request_counterpart`, `demo_bot_act` | `supabase/migrations/0006_requests.sql` |
| Seed | 14 simulated Pune mechanics, 3 with fuel delivery, the mockup characters | `supabase/seed/pune_seed.sql` |
| SQL tests (first) | 9 and 15 checks | `supabase/tests/0005_nearby.test.sql`, `0006_requests.test.sql` |
| Local SQL tooling | PGlite runner, parallel accept test on PostgreSQL 17 | `tools/sql_local/` |
| Models and repositories | `NearbyMechanic`, request models, `NearbyRepository`, `RequestRepository` (Supabase RPCs plus Realtime streams with a polling fallback) | `lib/core/models/`, `lib/core/services/nearby_repository.dart`, `request_repository.dart`, `request_providers.dart` |
| Ranking and price | `rankMechanics` (mirrors the SQL), `estimatePrice` | `lib/features/mechanics/domain/ranking.dart`, `lib/features/requests/domain/price_estimator.dart` |
| Routing | OSRM with a straight-line fallback | `lib/core/services/routing_service.dart` |
| Client screens | Nearby mechanics map, request builder, searching and accepted screen | `lib/features/mechanics/`, `lib/features/requests/` |
| Mechanic screens | Incoming card on the dashboard, accepted job with unlocked details | `lib/features/mechanic/` |
| Demo menu | "Bot accepts", escalation timer 90, 20 or 10 s | `lib/features/demo/screens/demo_menu_screen.dart` |

## 3. How it works
Diagrams: `diagrams/request-sequence.mmd`, `request-state-machine.mmd`, `dfd-level-0.mmd`, `dfd-level-1-request.mmd`, `ranking-algorithm.mmd`, `er-diagram.mmd`.

**Request and accept.** `create_request` stores the request and writes up to ten ranked candidates, each with an approximate card. `accept_request` takes `select ... for update` on the request row, so the second simultaneous caller waits, then sees the request is no longer searching and is refused with a plain message. The winner's transaction sets the mechanic, writes the start code, and expires the other cards. Two partial unique indexes (one open request per client, one active job per mechanic) are a safety net.

**Privacy unlock.** A candidate has no policy on `service_requests` and the card is a fixed whitelist of keys. After accept, each side calls `request_counterpart`, which answers only the client and the assigned mechanic and refuses before accept.

**Escalation.** The client app counts seconds (90 by default). Level 0 to 1 widens the radius from 5 to 10 km and adds new candidates; level 1 to 2 shows the tow or helpline offer. The request stays open.

Ranking pseudocode:
```
for each approved, online, located mechanic m:
  d = haversine(client, m);  skip if d > R
  proximity = max(0, 1 - d / R)
  rating    = jobs == 0 ? 0.7 : rating_avg / 5
  speciality = problem matches m ? 1 : 0
  response  = no history ? 0.5 : 1 - min(avg answer seconds, 120) / 120
  score = round(0.45*proximity + 0.25*rating + 0.20*speciality + 0.10*response, 4)
sort by score desc, then distance asc
```

## 4. Data changes
- Migrations: `0005_nearby.sql`, `0006_requests.sql` (append-only, not yet applied on the hosted project).
- Tables: `service_requests` (with partial unique indexes), `request_candidates`, `request_start_codes` (new, D-029). 19 tables in total.
- RLS: `service_requests` readable by the client, the assigned mechanic and admin; `request_candidates` by the named mechanic, the request's client and admin; `request_start_codes` by the request's client only. No direct writes on any of the three.
- RPC functions: `haversine_km`, `nearby_mechanics`, `create_request`, `accept_request`, `decline_request`, `escalate_request`, `cancel_request`, `set_request_status`, `request_counterpart`, `demo_bot_act`; internal helpers are closed to signed-in users.
- Realtime: `service_requests` and `request_candidates` added to the publication.
- Storage: none.

## 5. Screens
| Route | Purpose | Screenshot IDs |
|---|---|---|
| `/map/mechanics` | Mockup B: avatar pins, "N verified nearby", speciality chips, popup card, peek cards, masked phone with Call, ETA | S-P3-01, S-P3-02 |
| `/request/new` | Problem chips, description, vehicle, location, estimate; `?sos=1` sends at once; `?mechanic=` books one mechanic | S-P3-03 |
| `/request/:id` | Searching (radar, countdown, widening, tow and helpline offer) and accepted (mechanic card, timeline) | S-P3-04, S-P3-06 |
| `/m/dashboard` | Mockup C incoming card with swipe to accept | S-P3-05 |
| `/m/request/:id` | Offer card or the unlocked job details | S-P3-05 |
| `/demo` | "Bot accepts" and the escalation timer | |

Differences from the mockups: Back and area pills are on separate rows from the "N verified nearby" pill (a 360 px phone cannot fit all three); the mechanic's card has no map behind it (L-021); the registration number is hidden on the card, as DESIGN.md section 2 requires, although mockup C shows it.

## 6. Design decisions
D-026 ranking details, D-027 approximate cards, D-028 unlock through an RPC, D-029 start code table, D-030 radius not used for matching, D-031 one request and one job, D-032 `expired` unused, D-033 seed coordinates, D-034 OSRM fallback, D-035 local escalation counter, D-036 parallel proof, D-037 SOS path, D-038 cross-feature widget imports.

## 7. Tests
| Test ID | What it proves | Result |
|---|---|---|
| TC-P3-001, 002 | 9 and 15 SQL checks, both written before the migrations (they failed first) | Pass (local engine) |
| TC-P3-003 | 7 mutations of 0006 are all caught | Pass |
| TC-P3-004 | Six parallel accepts give one winner on real PostgreSQL 17; the test fails without the row lock | Pass (local) |
| TC-P3-005 | Seed is repeatable and ranks as expected | Pass (local) |
| TC-P3-006 to 013 | 55 new Dart tests: ranking equals the SQL numbers, estimator, escalation clock, masking, OSRM fallback, nearby map, builder, SOS, searching, escalation, mechanic card privacy, swipe, demo menu | Pass |
| TC-P3-014, 015 | Hosted SQL run; hand test on the phone | Not run |

Summary: 238 Dart tests pass (183 before this phase), 24 SQL checks pass locally, `flutter analyze` and `dart format` clean. Nothing from this phase has been run against the hosted project or on the phone.

## 8. Issues and fixes
| Symptom | Cause | Fix |
|---|---|---|
| A new mechanic ranked at the bottom with response speed 1.0 | `greatest(null, 0)` ignores null in PostgreSQL | `case when count(*) = 0 then 0.5 ...`; caught by re-running the 0005 test after 0006 |
| Design flaw found before it shipped: the assigned mechanic could have read the start code | A column on `service_requests` is readable by the assigned mechanic and Realtime streams whole rows whatever the column grants say | Moved to `request_start_codes` (D-029) with its own test (section 5b) |
| One mutation ("unlock without accept") survived | The test only checked the happy path | Added "client cannot unlock before accept" and "neither side after cancel" |
| Parallel test hung | The winner's transaction stayed open while losers waited on its row lock | Each connection commits or rolls back as soon as its call returns |
| A widget test saw more escalations than expected | After each escalation the screen called `ref.invalidate` on the request stream, which is redundant (the stream already delivers the change) and puts the provider back into loading, rebuilding the screen. I did not isolate which of the two caused the extra call | Removed the invalidate; the test then passed |
| Seed points in the wrong locality | First coordinates in DESIGN.md fell in Erandwane, a Magarpatta back road and Tathawade | Moved Kothrud, Hadapsar and Wakad (D-033) |

## 9. References used
R-019 to R-023 (embedded-postgres, pg, OSRM, Nominatim, helpline 1033). PGlite is R-018 from Phase 2.

## 10. Simulated parts and limitations
L-015 to L-021: seeded mechanics, demo bot, straight-line ETA, demo price ranges, hosted SQL not yet run, client-side escalation timer, no map behind the mechanic card.

## 11. Code excerpts worth quoting
| File and lines | Why it is worth showing |
|---|---|
| `supabase/migrations/0006_requests.sql`, `_accept_request_as` | The row lock and the single-winner update, the heart of the atomic accept |
| `supabase/tests/0006_requests.test.sql`, section 4 | A candidate's privacy and the two-accept test |
| `tools/sql_local/accept_race.mjs` | Real parallelism with six connections |
| `lib/features/mechanics/domain/ranking.dart` | Pure ranking function mirrored in SQL |

## 12. Open items for the human
- Apply `0005_nearby.sql`, `0006_requests.sql`, then run both tests and the seed on the hosted project (`supabase/README.md`), and record the result for TC-P3-014.
- Hand tests and screenshots S-P3-01 to S-P3-06 (see `PROGRESS.md`).
- The `phase-3-done` tag exists locally; there is still no git remote.


## Update, 2026-12-16 (hosted run)
Migrations 0005 and 0006 and the seed were applied on the hosted project through the Supabase connector, then `0005_nearby.test.sql` (9 checks) and `0006_requests.test.sql` (15 checks) passed there. TC-P3-014 is now Pass; TC-P3-015 (phone) is still Not run.
SQL result on the hosted ATG project: every test file ended with its checks passing (each run inside a transaction that was forced to roll back, so nothing was saved). Hand tests on the phone and a second device are still the human's.

## Closed, 2026-12-16
The human signed off the phone hand tests ("Works!") and asked for Phase 3 to be closed. TC-P3-015 is Pass (reported); the step-by-step results were not recorded. Screenshots S-P3-01 to 06 are still to capture (tracked in `screenshots-log.md`).
