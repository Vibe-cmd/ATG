# Limitations and simulated parts

Add a row the moment something is simulated, cut or fragile. The Limitations and Future scope chapter is built from this file.

| ID | Phase | Item | Type | What is real | What is simulated or missing | What a real version would need |
|---|---|---|---|---|---|---|
| L-001 | 1 | Device location | Simulated | Live GPS code path exists (Phase 2: `LiveLocationService` with permission flow, one fix, foreground stream; tested with a fake plugin) | Demo uses a set position in Pune; the live path has not been walked outdoors | Background location is out of scope |
| L-002 | 1 | Phone OTP | Simulated | Code generation and check | Code appears in an in-app inbox, not by SMS | Firebase Phone Auth or an SMS gateway |
| L-003 | 4 | Payment | Simulated | Quote, receipt, invoice | No money moves | Payment gateway in test then live mode |
| L-004 | 1 | Phone verification flag | Fragile | OTP code is generated, expires after 5 minutes and locks after 5 wrong tries | The check runs in the app, and users can edit their own `phone_verified` column | Server-side OTP check by RPC, or a real SMS provider |
| L-005 | 1 | SMS | Simulated | Rows in `sms_outbox`, delivered to the app by Realtime | Nothing is sent to a phone | SMS gateway behind `SmsService` |
| L-006 | 1 | Live service implementations | Cut | Interfaces and simulated versions for location, routing, places, OTP, SMS, payment, realtime, crash sensor | Live versions are stubs that throw `UnimplementedError` (location is built since Phase 2); `SimMover` arrives in Phase 4 | Build each live implementation |
| L-007 | 1 | Map tiles | Fragile | OpenStreetMap tiles with attribution | The public tile server has a fair-use policy and is not for heavy production use | A commercial tile provider or self-hosted tiles |
| L-008 | 1 | App logo | Resolved in Phase 2 | Supplied ATG logo bundled (D-018) | None | Nothing left |
| L-009 | 2 | Verification documents | Simulated | Upload to a private bucket with per-folder policies, admin review with signed links | In the demo profile the "documents" are bundled sample images, not real IDs; no check that an image is really an ID | Manual review against real documents, or a verification service |
| L-010 | 2 | Mechanic verification | Heuristic | Required documents must be approved before an admin can approve; every decision is logged | The admin decides by eye; there is no ID number check or background check | Government ID verification API |
| L-011 | 2 | Phase 2 SQL on the hosted project | Fragile | Migrations 0003 and 0004 and their tests pass on a local PostgreSQL engine | Local engine uses stand-in `auth` and `storage` schemas; hosted result is recorded only after the human runs the tests | Run `supabase/tests/0003` and `0004` on the hosted project and record it |
| L-012 | 2 | Profile photo (`avatars` bucket) | Cut | Bucket and policies exist | No upload screen yet; avatars show initials | Add a photo picker on the profile screen |
| L-013 | 2 | Map pin placement | Heuristic | Tap to move, area chips | The pin is not draggable (D-022) | Draggable marker |
| L-014 | 2 | Area name on Home | Heuristic | Nearest of the listed Pune localities (14 in `pune_areas.dart`) by straight-line distance, "Outside Pune" beyond 20 km | Not reverse geocoding; a point on a locality boundary shows the nearer centre | Places API behind `PlacesService` (Phase 5) |
| L-015 | 3 | Nearby mechanics | Simulated | 14 seeded mechanics with fixed positions, online, flagged `is_simulated`; real mechanics appear alongside them when approved and online | The seeded mechanics never move or answer on their own; their phones are `+91 90000 000NN` | Real mechanics with live positions from a background location service |
| L-016 | 3 | "Bot accepts" | Simulated | `demo_bot_act` accepts as a simulated candidate of the presenter's own request | Not a real mechanic; refuses real mechanics and other people's requests | Remove the bot in production |
| L-017 | 3 | ETA | Heuristic | Demo profile: straight line at 25 km/h, shown with "~". Live profile: OSRM public demo server, falling back to the straight line | The public OSRM server has no guarantee and may be blocked; ETAs on the candidate card are always straight line | Self-hosted routing or a paid routing API behind `RoutingService` |
| L-018 | 3 | Price estimate | Heuristic | Fixed demo ranges per problem (bikes 60%) | Not market data | Price list from real workshops |
| L-019 | 3 | Request engine tests on the hosted project | Fragile | SQL tests and the parallel accept test pass on local PostgreSQL engines (PGlite, then PostgreSQL 17) | The hosted result is recorded only after the human runs 0005, 0006, the seed and both tests | Run them on the hosted project and record it (TC-P3-014) |
| L-020 | 3 | Escalation timer | Heuristic | Runs in the client app; restarts if the screen is reopened | If the client closes the app, nothing widens the search until they return | A scheduled server job or a database timer |
| L-021 | 3 | Mechanic's incoming card | Cut | Approximate data, no map backdrop | Mockup C shows a map behind the card; Phase 3 shows the approximate area as text | Mini map of the approximate area |
| L-022 | 4 | Live location channel | Fragile | `loc:{request_id}` is a public broadcast channel; only the random request id keeps it private | Someone who learned the id could listen. Nothing is stored | A private channel with policies on `realtime.messages` |
| L-023 | 4 | Payment | Simulated | UPI, card and cash go through `SimulatedPaymentService`: a fake processing delay and a receipt number. The amount comes from the accepted quote; no money moves | "Paid" means "the demo recorded it" | A real gateway behind `PaymentService` (not in scope) |
| L-024 | 4 | Trip simulation | Simulated | The mechanic's app drives a marker along an OSRM route (or a straight line) at 30 km/h; time warp x5 or x10 shortens it. Only the foreground app broadcasts | If the mechanic's app is closed mid-trip, the client's marker stops and shows "Signal lost"; reopening restarts the trip from the simulated position | Live profile uses the phone GPS; a background service is out of scope |
| L-025 | 4 | Simulated mechanics | Cut | "Bot accepts" still only accepts; a seeded mechanic does not drive, chat or quote | Live job screens need a second real account for the full flow | Bot scripts in the Phase 6 Demo Director |
| L-026 | 4 | Invoice amounts | Heuristic | The PDF prints "Rs 1,250" instead of the rupee sign | Standard PDF fonts lack the glyph | Embed a font with the glyph |
| L-027 | 4 | Chat | Cut | Text only; no push notification when the app is closed; unread count shows while the app is open | A message can wait unseen | Push notifications (not in scope) |
| L-028 | 4 | Migrations 0007 and 0008 on the hosted project | Fragile | Applied on the hosted project (confirmed 2026-12-16); the SQL tests have passed on the local PostgreSQL engine, the hosted result is not yet reported | The hosted result is recorded only after the human runs the tests there | Run them and record it (TC-P4-013) |
| L-029 | 4 | Earnings today | Heuristic | "Today" is the Indian calendar day; it sums payments to the mechanic, not a payout | Not accounting | A ledger is out of scope |

Types: Simulated, Cut, Fragile, Heuristic.
