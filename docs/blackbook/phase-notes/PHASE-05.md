---
phase: 5
name: Chatbot, emergency, fuel and media
status: draft          # draft until the hand tests on the phone are done
dates: 2026-12-16 to 2026-12-16
maps_to_chapters: [4, 5, 6]
---

# Phase 5 — Chatbot, emergency, fuel and media

## 1. Objective
Make the help around the core job real: a rule-based chatbot that turns "my car won't start" into a request that already says "Likely dead battery"; an Emergency screen with safe dial tiles and the nearest hospital; fuel stations from OpenStreetMap that work with the network off; a simulated fuel delivery with a price fixed before ordering; and an optional photo and voice note that only the mechanic who accepts can see.

## 2. What was built
| Module | Purpose | Main files |
|---|---|---|
| Chatbot | Decision tree from a reviewed JSON file; tags build a triage note; ordered rules name the likely cause | `assets/chatbot/flows.json`, `lib/features/chatbot/domain/chatbot_flows.dart`, `chatbot_engine.dart`, `screens/chatbot_screen.dart` |
| Triage handoff | The note goes into the request and shows as chips on the mechanic's card and job screen | `request_builder_screen.dart`, `mechanic_job_screen.dart`, `incoming_request_card.dart` |
| Emergency | Master list of numbers, one logged tap per call, fake call sheet in demo, nearest hospital with a route | `0009_emergency_places.sql`, `lib/features/emergency/`, `lib/core/models/emergency.dart` |
| Places | OpenStreetMap fuel stations, chargers and hospitals: fetched once by a tool, bundled, with a live Overpass path and fallback | `tools/fetch_pune_places.dart`, `lib/core/services/overpass_places.dart`, `places_service.dart`, `assets/data/pune_places.json`, `supabase/seed/places_seed.sql` |
| Fuel stations | Filters, list, map and in-app route | `lib/features/fuel/screens/fuel_stations_screen.dart` |
| Fuel delivery | Server-priced order, fixed price, only to fuel mechanics, bill written on finish | `0010_fuel_media.sql`, `lib/features/fuel/screens/fuel_delivery_screen.dart`, `lib/core/widgets/fuel_order_card.dart` |
| Photo and voice note | Optional attachments with a private bucket and an after-accept read rule | `0010_fuel_media.sql`, `lib/core/services/media_service.dart`, `request_media_repository.dart`, `attach_media_card.dart`, `request_media_view.dart` |
| Admin master data | Edit fuel rates and emergency numbers | `lib/features/admin/screens/admin_master_screen.dart` |

## 3. How it works
**Chatbot** (diagram `diagrams/chatbot-flow.mmd`, generated from the file). Inputs: the flows file and the user's taps. Steps: each tap moves to the option's `next` node and adds its tag; when a node has an `end`, the engine looks at the rules in order, takes the first whose required tags are all present and whose flow was visited, and builds the note.
```
note = {problem, likely_cause?, symptoms[], flow, source: 'chatbot'}
rule = first r in rules where r.flow visited and r.requires subset of tags
```
Output: the end action (`create_request`, `open_fuel_delivery`, `open_fuel_stations`, `open_emergency`, `show_steps`) and the note.

**Fuel order** (diagram `diagrams/fuel-order-sequence.mmd`). The screen reads `fuel_prices` for a preview. `create_fuel_request` works out `litres x rate + fee` on the server, stores the rate and the fee with the request and offers it only to online mechanics near the client with `offers_fuel_delivery`. A trigger refuses a quote on a fuel job. When the mechanic marks the job done, `set_request_status` writes an accepted bill (`Petrol (5 L)` and `Delivery fee`), so payment, invoice and history work as for any job. Job lifecycle: `diagrams/job-lifecycle-activity.mmd` has the fixed-price branch.

**Media**. The client uploads to `request-media/<client id>/<request id>/photo.ext` or `voice.ext` after the request exists, then `attach_request_media` saves the two paths after checking them against a pattern. The select policy lets the client, the assigned mechanic and an admin read; a candidate is not the assigned mechanic until accept, so the unlock needs no extra code.

**Places**. `tools/fetch_pune_places.dart` asks Overpass for each kind separately (a combined query was too heavy), retries with a doubling pause and a second server, and writes a compact JSON file and a seed file. The demo profile reads the JSON, so the stations and the hospital card work with the network off.

## 4. Data changes
- Migrations: `0009_emergency_places.sql`, `0010_fuel_media.sql`, `0011_revoke_fuel_trigger_execute.sql` (one revoke, added after the security advisor flagged the trigger helper). All three and the places seed were applied to the hosted project on 2026-12-16 (L-038); the SQL tests were not run there.
- Tables: `emergency_numbers` (5 seeded rows), `emergency_events`, `places_cache`, `fuel_prices` (2 seeded rows). `service_requests` gains `fuel_rate` and `fuel_fee`. The enum `emergency_kind_t` gains `general`. The table count stays 19 (all four were already in the 19 of `DESIGN.md`).
- RLS: all four tables select for signed-in users (events: owner or admin); no app write grants; every write goes through a function.
- Functions: `admin_set_emergency_number`, `log_emergency_event`, `admin_set_fuel_price`, `create_fuel_request`, `attach_request_media`; `_build_card` and `set_request_status` replaced (append-only: `create or replace` in the new file); two triggers (`service_requests_priced_fuel_order`, `quotes_fuel_fixed`).
- Storage: bucket `request-media` (private, 5 MB, JPEG, PNG, WebP and audio only) with insert, update and select policies.

## 5. Screens
| Route | Purpose | Screenshot IDs |
|---|---|---|
| `/chatbot?start=<flow>` | The rule-based chat; end panel with what the mechanic will see | S-P5-01, S-P5-02 |
| `/emergency` | Dial tiles and nearest hospital | S-P5-03 |
| `/fuel/stations?fuel=` | Stations list, map and route | S-P5-04 |
| `/fuel/delivery?fuel=` | Order fuel with the demo-rate breakdown | S-P5-05 |
| `/m/job/:id` | The mechanic sees the fuel order, or the photo and voice note after accept | S-P5-06 |
| `/a/master` | Edit fuel rates and emergency numbers | not logged |

## 6. Design decisions
D-051 chatbot as a JSON tree with ordered rules; D-052 the `open_fuel_stations` end, EV as towing; D-053 the note travels as `extra`; D-054 text kind for numbers, enum for events; D-055 events through a function; D-056 bundled places and a fetch tool; D-057 untagged stations assumed petrol and diesel; D-058 rate and fee kept on the request; D-059 the server prices the order; D-060 fixed price, the bill written on finish; D-061 the media bucket and its read rule; D-062 sample photo and tone in demo; D-063 30 s voice notes; D-064 upload after the request; D-065 the master data screen; D-066 `ServiceRequest.copyWith`.

## 7. Tests
| Test ID | What it proves | Result |
|---|---|---|
| TC-P5-001 to 003 | Chatbot file, every path and rule, request with a likely cause | Pass |
| TC-P5-004 | 0009 SQL: 7 checks, 8 of 10 mutations caught (2 equivalent) | Pass (local) |
| TC-P5-005 to 007 | Places, emergency screen, fuel stations | Pass |
| TC-P5-008 | 0010 SQL: 14 checks, 15 of 15 mutations caught | Pass (local) |
| TC-P5-009 to 013 | Fuel and media models, fuel delivery, mechanic fuel job, photo and voice note, admin screen | Pass |
| TC-P5-014 | Whole suite, analyze, format | Pass |
| TC-P5-015, 016 | Place fetch against the real servers; debug APK build | Pass |
| TC-P5-017 | The phase on the phone with the hosted backend | Not run |

Summary: 421 Dart tests (298 before, 123 added), 21 SQL checks in two new files, `flutter analyze` and `dart format` clean. Nothing was run against the hosted project. The live camera, gallery and microphone were not run.

## 8. Issues and fixes
| Symptom | Cause | Fix |
|---|---|---|
| The path-enumeration test called `expect` outside a test, then looped forever on a loop | Test helper design | The helper throws `StateError` at depth 20; the test collects what it saw |
| A private type in a public signature (lint) | `_Path` returned by a public method | Renamed `ChatPath` |
| Widget tests that loaded the flows through `rootBundle` hung under fake time | The bundle needs real time | The harness overrides the provider to read the file; one `runAsync` test checks the bundle declaration |
| Price estimate and button below the fold in tests | The new cards pushed them down | `scrollTo` and `.last` finders; one existing Phase 3 test needed `scrollTo` for the estimate |
| The emergency tile overflowed its grid cell by 29 px | Fixed aspect ratio of a grid | Two-tile rows in `IntrinsicHeight`, so a tile is as tall as it needs |
| The voice-note row overflowed by 76 px on a 360 px phone | A `Row` with two pills | `Wrap` |
| The fetch tool failed three times | Busy public servers, a hard-coded 25 s timeout, and one heavy combined query | One query per kind, a doubling pause, a second server, the patience value used for the timeout; the fourth run wrote 1,037 places |
| `0010` test: "ordering for someone else's vehicle accepted" | The test looked the other user's vehicle up under the first user's role, so row security hid it and the id was null | The id is read before the role switch (a test fix; the function was right) |
| An old services test expected the places service to be a stub | Phase 1 test | Updated to expect the Overpass service with the bundled fallback |

## 9. References used
R-026 `record`, R-027 `audioplayers`, R-028 Overpass API, R-029 emergency numbers (unverified).

## 10. Simulated parts and limitations
L-030 demo fuel rates, L-031 fuel delivery and its payment, L-032 fuel types guessed, L-033 hospitals include clinics, L-034 media in demo, L-035 chatbot is not a diagnosis, L-036 emergency numbers unverified, L-037 place list is a snapshot, L-038 migrations not on the hosted project, L-039 storage checks are local.

## 11. Code excerpts worth quoting
| File and lines | Why it is worth showing |
|---|---|
| `lib/features/chatbot/domain/chatbot_engine.dart` 160 to 190 | The whole of the "AI": ordered rules over tags |
| `supabase/migrations/0010_fuel_media.sql` 206 | The server's price: `round(p_litres * price.price_per_litre + price.delivery_fee, 2)` |
| `supabase/migrations/0010_fuel_media.sql` 266 to 320 | `set_request_status` writing the fixed-price bill |
| `supabase/migrations/0010_fuel_media.sql` 370 | The one policy that makes photos unlock at accept |
| `lib/core/services/overpass_places.dart` 191 | Endpoint failover with a doubling pause |

## 12. Open items for the human
- Optional: run the two SQL test files on the hosted project (they roll back). The migrations and the seed are already applied.
- Confirm the emergency numbers for Maharashtra (R-029).
- Hand tests (in `PROGRESS.md`) and screenshots S-P5-01 to S-P5-06.
- Run the live photo and voice note on the phone once (switch the Demo menu to the live profile, which makes calls real, so do not tap an emergency tile).
- The Supabase "Leaked password protection" setting is still off (Auth setting).
