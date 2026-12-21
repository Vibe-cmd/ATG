# ATG (Anytime Garage) — Design

> ATG is an Android app that connects a stranded driver to the nearest verified mechanic or emergency service, with live location, chat and a tracked job from SOS to invoice. One app serves three roles (Client, Mechanic, Admin) through a role switch. It is a final-year diploma project that will be demonstrated indoors, so location, SMS, payment and fuel delivery are simulated behind swappable interfaces, and a Demo Director panel runs repeatable scenarios in Pune.

## 1. Overview
- **Core job:** Get a stranded driver from "my car has broken down" to "a verified mechanic accepted and is on the way" in under a minute, and keep them informed until the job is done.
- **Target users:** Drivers in trouble on a phone (Client). Independent mechanics and workshops who want nearby jobs (Mechanic). One moderator who approves mechanics and watches the platform (Admin).
- **Success looks like:** In a live indoor demo, a presenter completes five scenarios without a hitch: happy-path breakdown, no-one-accepts escalation, simulated crash SOS, fuel delivery, and mechanic onboarding with admin approval. The blackbook can be written from notes captured during the build.
- **Non-goals:** Production launch, real payments, real SMS or push, on-road testing, support outside Pune, iOS.

## 2. Assumptions and open questions
- **Assumed:**
  - Android only, built with Flutter (stable channel). Dart syntax is close to Java, which lowers the learning curve.
  - One hosted Supabase project on the free tier. No local Docker setup is required.
  - Demo city is Pune. Seed coordinates below are approximate area centres and are verified on the map in Phase 3.
  - Presenter uses one Android phone plus an emulator or second phone for two-device demos. A bot-mechanic mode covers single-device demos.
  - All seed people, phone numbers and registration plates are fictional. In demo mode the app never dials a real number.
  - The UI follows the supplied mockup `docs/design/style-3-glass-haven.html`. That file calls a `shared.js` (map and avatar helpers) that was not supplied. It is only needed to view the mockup, not to build the app.
  - The mockup's Mechanic screen mixes the incoming-request and active-job states. The app splits them: before accept the card hides the client's registration number, exact pin, phone and photo. After accept they unlock.
  - Team size and submission date are unknown. Phases are sized for roughly one chat each.
- **Open:**
  - College blackbook format and template. Default: generic diploma report outline in `docs/blackbook/BLACKBOOK_PLAN.md`, adapted in Phase 9.
  - Whether a second physical device is available for demos. Default: bot mode.

## 3. Feature scope
Must = MVP. Should = V1, built after Must in order. Later and Cut are listed with reasons.

### MVP (Must)
- **Sign-up and login with simulated OTP, one app, role switch.** Email and password through Supabase Auth, phone OTP simulated. *Why:* every flow needs identity, and the role switch is the "one app" decision.
- **Garage.** Save vehicles, mark a default, auto-attach it to every request. *Why:* nobody types a registration number during a breakdown.
- **Live location (simulated GPS in Pune).** *Why:* the whole job is "where am I".
- **Nearby mechanics map with popups.** Pins at real positions, popup with photo, name, speciality, rating, distance, call and request. *Why:* the client picks who helps.
- **SOS and booking request, accept and decline.** *Why:* the core loop.
- **Client location unlock on accept.** *Why:* privacy and a visible rule in the demo.
- **Live mechanic tracking with ETA.** *Why:* the moment that makes the demo feel real.
- **Chat between client and mechanic.** *Why:* required, and it lets them agree details.
- **History for both sides.** *Why:* required.
- **Nearby fuel stations (petrol, diesel, CNG, EV).** *Why:* required.
- **Emergency screen with direct calling and logging.** 112, ambulance 108, police 100, fire 101, highway 1033. *Why:* required. Numbers live in `emergency_numbers` and are confirmed for Maharashtra before the demo.
- **Rule-based chatbot with triage handoff.** Opens the Home screen with quick replies and passes answers to the request as a triage note. *Why:* required and shown in the mockup.
- **Mechanic sign-up with document verification and admin approval.** *Why:* required.
- **SOS auto-escalation.** No accept in 90 s widens the radius, then offers tow or helpline. *Why:* turns a failure case into a demo highlight.
- **Simulated SMS inbox.** OTPs and alerts appear in an in-app inbox. *Why:* makes simulated messages visible.
- **Demo Director panel.** Simulated position, bot mechanics, time warp, fake crash, reset, scripted scenes. *Why:* makes an indoor demo repeatable.

### V1 (Should)
- **Crash-detection SOS with settings.** Sensitivity preset, threshold, stillness window, countdown, require-driving gate, who is alerted, live sensor graph, test mode.
- **Fuel delivery (simulated).** Order 2, 5 or 10 litres of petrol or diesel at editable demo rates.
- **Start-job OTP.** Four-digit code the client reads to the mechanic on arrival.
- **Photo and voice note with request.**
- **Quote, simulated payment and PDF invoice.**
- **Smart mechanic ranking.** Score from distance, rating, speciality match and response speed.
- **Trusted contact alert.** SMS with a live location link, shown in the simulated inbox.
- **Digital glovebox.** RC, insurance, PUC and service dates with expiry chips.
- **Ratings and reviews.**
- **Admin analytics and hotspot map.** Charts from seeded history.

### Later
- **Multilingual interface (English, Hindi, Marathi).** *Build when:* the core is stable and time remains.
- **Favourite mechanics.** *Build when:* history is done.
- **Push notifications (FCM).** *Build when:* a real device test outside the demo is planned.
- **Real OTP (Firebase Phone Auth) and a payment gateway test mode.** *Build when:* the app is ever released.

### Cut (deliberately excluded)
- **Custom backend server or microservices.** *Why cut:* Supabase gives Postgres, auth, storage and realtime. A server adds hosting, deployment and another language to explain.
- **In-app, VoIP or masked calling.** *Why cut:* telephony infrastructure for no demo gain. Direct dial only.
- **Real payment gateway, real SMS, real push.** *Why cut:* needs accounts, keys, fees and compliance for an indoor demo. Simulated behind interfaces.
- **AI or LLM chatbot.** *Why cut:* the requirement is a good non-AI chatbot. A decision tree is deterministic and demo-safe.
- **Separate admin web app.** *Why cut:* a second codebase. Admin is a role inside the app.
- **Mechanic wallet, payouts, commission.** *Why cut:* a second product.
- **Parts marketplace, community or social features.** *Why cut:* second products.
- **Background location service and offline-first sync.** *Why cut:* Android background limits and sync conflicts. Location runs in the foreground only. Listed as a limitation.
- **Multi-city, geofencing, iOS.** *Why cut:* no demo value outside Pune on Android.
- **Real ambulance or police dispatch integration.** *Why cut:* not possible or safe in a project. Direct dial and a logged event only.

## 4. User experience

### Primary flow (breakdown)
1. Client opens the app. Home shows greeting, default vehicle chip with live location, SOS button, action dock and the chatbot bubble.
2. Client taps a chatbot quick reply (for example "Won't start"). The bot asks one or two follow-ups and builds a triage note ("Likely dead battery").
3. Client either holds SOS for 1.5 s (broadcast to nearby mechanics) or opens Mechanic and picks a mechanic from the map.
4. Mechanics see a request card with approximate distance, problem, vehicle and estimated price range. One swipes to accept. Everyone else's card disappears.
5. Client's exact location, registration, phone and chat unlock for that mechanic. Client sees the mechanic approach with an ETA.
6. On arrival the client reads a 4-digit code. The mechanic enters it to start the job, then sends a quote.
7. Client accepts the quote. Mechanic completes the job. Client pays on a simulated screen, receives a PDF invoice and rates the mechanic.

### Key screens
| Route | Screen | Notes |
|---|---|---|
| `/welcome` `/signup` `/otp` `/login` | Auth | OTP code appears in the SMS inbox overlay |
| `/home` | Client Home and SOS | Mockup A. Area text is the nearest Pune locality ("Baner, Pune", "Outside Pune" beyond 20 km). The inbox, demo menu and garage links live on the profile screen |
| `/map/live` | Live location | Marker, recenter, address pill; the simulated position moves by tap or area chip (Phase 2) |
| `/map/mechanics` | Nearby mechanics | Mockup B |
| `/request/new` | Request builder | Kind, problem, photo, voice note, vehicle. Phase 5: the optional photo and voice note (30 s) are uploaded after the request is made and unlock for the mechanic at accept; the chatbot's triage note arrives as chips |
| `/request/:id` | Live job (client) | Map, ETA, status timeline, chat, start OTP, quote, pay |
| `/fuel/stations` `/fuel/delivery` | Fuel stations, fuel delivery | Stations: petrol, diesel, CNG and EV filters, a map with an in-app route, works offline from the bundled OpenStreetMap list (`?fuel=` starts on a filter). Delivery: 2, 5 or 10 litres of petrol or diesel, a price breakdown labelled "Demo rates", fixed price, offered only to fuel mechanics; no quote |
| `/emergency` | Emergency | Dial tiles for 112, 108, 100, 101 and 1033 from `emergency_numbers` (built-in fallback), each tap logged; nearest hospital with a route. The demo profile shows the fake call sheet and never dials |
| `/chatbot` | Chatbot | Full-screen version of the Home bubble; `?start=<flow>` opens one flow |
| `/garage` `/garage/vehicle/:id` | Garage, glovebox | Expiry chips ("Expires in N days"; amber within 30 days, red when past). `id` is `new` to add a vehicle |
| `/history` `/history/:id` | History | Rebook, invoice |
| `/settings/crash` | Crash detection settings | Live graph, test mode |
| `/inbox` | Simulated SMS inbox | Also an overlay toast |
| `/m/onboarding` `/m/dashboard` `/m/request/:id` `/m/job/:id` `/m/history` `/m/profile` | Mechanic | Mockup C. `/m/onboarding` is open to every verified account (a client registers there); the server adds the mechanic role on submit. `/m/dashboard` shows pending, needs-changes, suspended or the online switch by `verification` |
| `/a/queue` `/a/mechanic/:id` `/a/analytics` `/a/requests` `/a/master` | Admin | Verification, charts, heatmap. Phase 5 builds `/a/master`: edit the demo fuel rates and the emergency numbers. Phase 2 builds the queue (filters with counts) and the detail screen (per-document approve or reject, then approve, reject, suspend or reinstate) |
| `/demo` | Demo Director | Hidden: long-press the logo |
| `/gallery` | Component gallery | Development only, built in Phase 1 |
| `/map/spike` | Map spike: tinted OSM tiles, simulated position, frame-time pill | Phase 1 only; reachable in every state like `/demo` and `/gallery`; replaced by `/map/mechanics` in Phase 3 |

### Design direction: Glass Haven (decided)
Source of truth: `docs/design/style-3-glass-haven.html`. Open it in a browser for reference.

**Palette**
| Token | Value | Use |
|---|---|---|
| azure | `#1b84fc` | Primary, links, CTA |
| azureLight | `#78acfc` | Gradients, secondary |
| azureCta | `#4d9bff` | CTA gradient end (`#1b84fc` to `#4d9bff`) |
| violet | `#8a6bff` | Gradient accent (headline gradient, bot badge) |
| navy | `#0b2a55` | Headlines |
| ink | `#1f2f4a` | Body |
| mute | `#6b7e99` | Secondary text |
| red | `#ef5b6b` | SOS and ambulance. SOS button gradient `#ff8a96`, `#ef5b6b`, `#d93a50` |
| ok | `#22b07d` | Success, online, verified |
| sky | `#eaf3ff` | Screen base. Backgrounds blend `#bcdcff`, `#e4efff`, `#f3ecff` with blurred orbs `#8ec5ff` and `#c9b6ff` |

**Type:** Plus Jakarta Sans, weights 400 to 800, bundled in `assets/fonts/` so the demo works offline. 800 for headlines with tight tracking (-0.9 to -2.5 px), 600 for body, 11 to 13 px for captions.

**Glass surface:** white at 62%, hairline border white at 85% (1.5 px), backdrop blur 22 px with saturation 160%, shadow `0 10 30 rgba(27,80,160,.14)`, inner top highlight. Radius 24 to 32 for cards, 99 for pills. In Flutter this is `ClipRRect` + `BackdropFilter(ImageFilter.blur(sigmaX: 22, sigmaY: 22))`. Keep the number of simultaneous blurred surfaces low and add a `reduceEffects` fallback (opaque translucent fill) for slow devices.

**Rules from the mockup:** every action is a pill; hold SOS for 1.5 s with a progress ring; swipe to accept instead of tiny buttons; the chatbot opens first with one-tap replies; the phone number is masked with a Call pill; status chips use ok green and red.

**Shared widgets** (built in Phase 1, `lib/core/widgets/glass/`): `GlassCard`, `GlassPill`, `OrbBackground`, `SosButton`, `SwipeToAccept`, `QuickReplyChip`, `KvTile`, `AvatarBadge`, `PrimaryCta`, `StatusTimeline`.

**Map tint:** OSM tiles are colourful, so tint them toward the sky palette with a `ColorFiltered` layer. The tile URL is a config value so a paler style can be swapped in.

## 5. Tech stack
| Layer | Choice | Why | Rejected alternative |
|---|---|---|---|
| Language and UI | Dart and Flutter (stable), Android target | One codebase, strong blur and animation support for Glass Haven, `flutter_map` for OpenStreetMap | React Native: needs a MapLibre or WebView layer for OSM |
| State | `flutter_riverpod` (no codegen) | Easy to override services with simulated versions in tests and demo | BLoC: more boilerplate |
| Routing | `go_router` | Role-based redirects | Navigator 1.0 |
| Map | `flutter_map`, `latlong2`, OSM tiles | Free, no billing, fits the OSM decision | Google Maps: needs billing |
| Routing and places | OSRM public server for routes, Overpass for fuel stations, chargers and hospitals, both with offline fallbacks | Free and keyless. Fallbacks protect the demo | Google Directions and Places |
| Backend | Supabase only. No custom server | Postgres, auth, storage, realtime and RPC in one place | Spring Boot: another deployable and language to maintain |
| Database | Supabase Postgres, plain SQL migrations, haversine in SQL | Relational data, RLS, no PostGIS needed at this size | Firestore: weak for relational joins |
| Realtime | Supabase Realtime (Postgres changes for state, Broadcast for live location) | Same service as the data, so one connection and one security model | Firebase RTDB: a second data store to keep in sync. Firebase stays optional behind `RealtimeService` |
| Auth | Supabase Auth, email and password. Phone OTP simulated at app level | Managed, no hand-rolled auth | Firebase Phone Auth: real SMS, not needed |
| Storage | Supabase Storage: `avatars`, `mechanic-docs` (private), `request-media` | Same project | Cloud buckets |
| Sensors | `sensors_plus` | Accelerometer for crash detection | Native channel |
| Media | `image_picker`, `record`, `audioplayers` | Photo and voice note | Custom plugins |
| PDF | `pdf`, `printing` | Invoice generation and share | Server-side PDF |
| Charts | `fl_chart` | Analytics and live accelerometer graph | Custom painters |
| Calling | `url_launcher` (`tel:`), wrapped by `DialerService` | Direct call only | VoIP |
| Tests | `flutter_test`, `mocktail`, `integration_test`, plain SQL tests | Fakes through Riverpod overrides | Heavy E2E tools |
| Lint | `flutter_lints`, `dart format` | Standard | Custom lint rules |

Estimated hosting cost: Rs 0 per month on the Supabase free tier. Free projects can pause after a period of inactivity (check current policy), so open the project dashboard the day before the demo.

## 6. Architecture

```mermaid
flowchart LR
  subgraph APP["ATG Flutter app, one APK"]
    UI["Features: client, mechanic, admin, demo"]
    SV["Service interfaces"]
    SIM["Simulated implementations"]
    LIVE["Live implementations"]
    UI --> SV
    SV --> SIM
    SV --> LIVE
  end
  LIVE --> SB[("Supabase: Postgres, Auth, Storage, Realtime")]
  SIM --> SB
  LIVE --> OSM["OSM tiles"]
  LIVE --> OSRM["OSRM routes"]
  LIVE --> OVP["Overpass places"]
```

### Modularity rules
- A feature folder depends only on `lib/core`. Features never import another feature's screens or providers. Shared models live in `lib/core/models`.
- Every outside dependency sits behind an interface in `lib/core/services/`. A provider picks the simulated or live implementation from `AppConfig.simProfile` (`demo` or `live`) and from runtime toggles in the Demo Director.
- Business rules live in Postgres RPC functions, not in the app, so a UI change never changes a rule.

### Service interfaces
| Interface | Live implementation | Simulated implementation |
|---|---|---|
| `LocationService` | `geolocator` | `SimLocationService` (fixed Pune point, drag-to-move, replay of a route) |
| `RoutingService` | `OsrmRoutingService` | `StraightLineRoutingService`, pre-baked demo routes |
| `PlacesService` | `OverpassPlacesService` | `CachedPlacesService` from `assets/data/pune_places.json` and `places_cache` |
| `OtpService` | stub that throws `UnimplementedError` | `SimulatedOtpService` (writes `sms_outbox`, code shown in inbox) |
| `SmsService` | stub | `SimulatedSmsService` (writes `sms_outbox`) |
| `PaymentService` | stub | `SimulatedPaymentService` (fake processing, receipt number) |
| `RealtimeService` | `SupabaseRealtimeService` | in-memory fake for tests. Firebase version optional |
| `CrashSensorService` | `AccelerometerCrashSensor` | `SimulatedImpactSensor` (button and slider) |
| `DialerService` | `UrlLauncherDialer` | `DemoDialer` (shows a fake call sheet and never dials) |
| `MoverService` | n/a | `SimMover` moves a marker along a polyline with a speed and time-warp factor |

**Safety rule:** when `simProfile == demo`, `DialerService` must be `DemoDialer`. Emergency numbers are never dialled in demo mode.

### Sequence: request, accept, track
```mermaid
sequenceDiagram
  participant C as Client app
  participant DB as Supabase RPC and Realtime
  participant M as Mechanic app
  C->>DB: rpc create_request(kind, vehicle, problem, location, triage)
  DB->>DB: insert request, build request_candidates (ranked)
  DB-->>M: realtime: new candidate card (approximate data only)
  M->>DB: rpc accept_request(id)
  DB->>DB: lock the request row, atomic update where status is searching, write the start code (its own table), expire other candidates
  DB-->>C: realtime: status accepted
  DB-->>M: realtime: exact location unlocked
  loop every 2 s while en route
    M-->>C: broadcast loc:{request_id} (lat, lng, speed)
  end
  M->>DB: rpc verify_start_otp(id, code)
  DB-->>C: status in_service
```

### Request state machine
`searching` → `accepted` → `en_route` → `arrived` → `in_service` → `completed`. Side exits: `cancelled` (client or system) and `expired` (no mechanic after escalation). Only the assigned mechanic can move forward, enforced in `set_request_status`. `in_service` is entered only through `verify_start_otp`. `completed` requires an accepted quote when any quote exists (rule in `0008_billing.sql`, D-040); a job with no quote can finish with no bill.

### Escalation
Timer runs in the client app and calls `escalate_request`. Defaults: 90 s, radius 5 km then 10 km. Level 0 searching, level 1 radius widened, level 2 offer tow or helpline (request stays open until the client cancels). The Demo Director shortens the timer.

### Smart ranking
`score = 0.45 * proximity + 0.25 * rating + 0.20 * speciality_match + 0.10 * response_speed`, each normalised to 0 to 1, where `proximity = max(0, 1 - distance / radius)`. Implemented as a pure Dart function `rankMechanics` (unit tested) and mirrored in `nearby_mechanics`. Weights are constants in one file.

### Data model (Supabase Postgres, 20 tables)
Enums: `role_t` (client, mechanic, admin), `verification_t` (pending, approved, rejected, suspended), `vehicle_kind_t` (car, suv, bike, ev), `fuel_t` (petrol, diesel, cng, ev, hybrid), `request_kind_t` (sos, booking, fuel_delivery), `problem_t` (flat_tyre, dead_battery, wont_start, engine_trouble, out_of_fuel, accident, lockout, towing, warning_light, other), `request_status_t` (searching, accepted, en_route, arrived, in_service, completed, cancelled, expired), `candidate_resp_t` (pending, accepted, declined, expired), `quote_status_t` (proposed, accepted, rejected), `pay_method_t` (upi, card, cash), `doc_type_t` (trade_cert, govt_id, selfie, workshop_licence), `review_status_t` (pending, approved, rejected), `emergency_kind_t` (ambulance, police, fire, highway_helpline, towing, crash), `source_t` (manual, crash_detect), `crash_outcome_t` (cancelled, sos_sent, test), `sms_kind_t` (otp, alert, receipt, info), `crash_preset_t` (low, medium, high, custom, demo).

| Table | Key columns | Relations |
|---|---|---|
| `profiles` | id (matches the auth user id for real sign-ups; no foreign key, so simulated mechanics can exist without logins), full_name, phone, phone_verified, email, photo_url, roles `role_t[]`, active_role, emergency_contact_name, emergency_contact_phone, language, created_at | one per person |
| `vehicles` | id, owner_id, kind, make, model, year, fuel, reg_number, color, is_default, insurance_expiry, puc_expiry, service_due_date | owner_id to profiles. One default per owner |
| `mechanic_profiles` | user_id, workshop_name, address, area, experience_years, specialities `text[]`, vehicle_kinds, service_radius_km, verification, reject_reason, is_online, lat, lng, last_seen, rating_avg, jobs_count, offers_fuel_delivery, is_simulated, photo_url | user_id to profiles |
| `mechanic_documents` | id, mechanic_id, doc_type, file_path, review_status, reviewed_by, reviewed_at, note | mechanic_id to mechanic_profiles |
| `service_requests` | id, client_id, vehicle_id, mechanic_id (null until accept), kind, problem, description, triage_note jsonb, photo_path, voice_path, client_lat, client_lng, address_text, status, search_radius_km, escalation_level, est_min, est_max, fuel_type, fuel_litres, fuel_amount, fuel_rate, fuel_fee (the rate and fee used, kept so a later rate change cannot touch an order; Phase 5), created_at, accepted_at, arrived_at, started_at, completed_at, cancelled_reason | links client, vehicle, mechanic |
| `request_candidates` | request_id, mechanic_id (composite key), distance_km, score, card jsonb, notified_at, response, responded_at | card holds only approximate data: first name, vehicle make, model and fuel (no registration), distance rounded to 0.1 km, position rounded to 0.01 degree, locality text, estimate, triage chips |
| `request_start_codes` | request_id (primary key), code (four digits), attempts, locked_until, created_at | Added in Phase 3 (D-029); `attempts` and `locked_until` added in Phase 4 (D-039). The start code is not a column of `service_requests` because the assigned mechanic can read that row and Realtime streams whole rows; only the client may read this table, nobody writes it directly. `accept_request` creates the code; `verify_start_otp` checks it: a wrong code is an answer with the tries left, and five wrong codes lock the job for 60 s |
| `messages` | id, request_id, sender_id, body (1 to 1000 characters), kind (`text`), sent_at, read_at | request_id to service_requests. Written only by `send_message` (parties of an active job); `mark_messages_read` sets `read_at` for the other party's messages |
| `quotes` | id, request_id, mechanic_id, items jsonb (`label`, `qty`, `price`; 1 to 10 lines), total (added up by the server), status (`proposed`, `accepted`, `rejected`), created_at, responded_at | request_id. One live (proposed or accepted) quote per request (D-041) |
| `payments` | id, request_id (unique), payer_id, method (`upi`, `card`, `cash`), amount (taken from the accepted quote), status, receipt_no (unique, `ATG-YYMMDD-NNNN`), paid_at | request_id. Simulated: no money moves (D-042, L-023) |
| `reviews` | id, request_id (unique), reviewer_id, mechanic_id, rating 1 to 5, comment (up to 500 characters), created_at | request_id. `submit_review` also updates the mechanic's `rating_avg` and `jobs_count` |
| `emergency_events` | id, user_id, kind (`emergency_kind_t`, with `general` added in Phase 5), source, lat (null or both), lng, created_at | user_id. Written only by `log_emergency_event` |
| `crash_settings` | user_id, enabled, preset, threshold_g, stillness_seconds, countdown_seconds, require_driving, min_speed_kmh, alert_contact, auto_open_sos, updated_at | user_id |
| `crash_events` | id, user_id, peak_g, stillness_ok, outcome (`cancelled`, `sos_sent`, `test`), request_id (kept when the request is deleted), created_at | user_id, request_id |
| `demo_registry` | user_id (references profiles), who (`client`, `mechanic`, `admin`, `presenter`, `bot`), base_rating, base_jobs, created_at | Added in Phase 6 (D-073, the 20th table). RLS on, no policies, no API access. Tells `demo_reset` which accounts are the demo's |
| `sms_outbox` | id, to_user_id, to_phone, body, kind, read, created_at | simulated SMS inbox |
| `fuel_prices` | fuel_type (petrol or diesel), price_per_litre (more than 0, at most 500), delivery_fee (0 to 1000), updated_at | DEMO rates (petrol 104.50, diesel 92.00, fee 50), changed only by `admin_set_fuel_price` |
| `emergency_numbers` | id, kind (text, unique: general, ambulance, police, fire, highway_helpline), label (1 to 60 characters), number (3 to 5 digits), region, sort_order, updated_at | master data, changed only by `admin_set_emergency_number`. Seeded 112, 108, 100, 101, 1033 (to be confirmed for Maharashtra before the demo, R-029) |
| `places_cache` | osm_id (text, `node/123`), kind (fuel, charging, hospital), name, brand, lat, lng, tags jsonb, fetched_at | filled by `supabase/seed/places_seed.sql` from `tools/fetch_pune_places.dart` (1,037 places, 2026-12-16). The app reads the bundled `assets/data/pune_places.json` instead (D-056) |
| `admin_actions` | id, admin_id, action, target_type, target_id, note, created_at | audit log |

### RPC functions (all rules live here)
`nearby_mechanics`, `create_request`, `accept_request`, `decline_request`, `escalate_request`, `set_request_status`, `request_counterpart` (the other party's name, phone, vehicle with registration and exact pin; refuses until a mechanic has accepted and then answers only the client and the assigned mechanic), `verify_start_otp`, `send_message`, `mark_messages_read`, `save_mechanic_position`, `propose_quote`, `respond_quote`, `pay_request`, `cancel_request`, `submit_review`, `save_crash_settings` and `log_crash_event` (Phase 6, `0012`; ranges enforced, the linked request must be the caller's), `demo_seed`, `demo_reset` and `demo_bot_act` (Phase 6, `0013`; admin only, admin only, and the client of the request driving a simulated mechanic only), `create_fuel_request` (2, 5 or 10 litres of petrol or diesel; the server works out litres x rate + delivery fee, keeps rate and fee on the request and offers it only to online mechanics near the client who deliver fuel; `set_request_status` then writes the accepted bill when the job is marked done, and a mechanic cannot quote a fuel job), `attach_request_media` (the client records the uploaded photo and voice note paths), `log_emergency_event`, `admin_set_fuel_price`, `admin_set_emergency_number`, `job_history` (the caller's finished jobs with bill, payment and rating, as client or as mechanic), `mechanic_earnings_today`, `admin_review_document`, `admin_set_verification`, `admin_stats`, `demo_bot_act` (acts only on requests whose mechanic has `is_simulated = true`), `demo_seed`, `demo_reset` (admin only).

### Row level security (RLS on every table)
| Table | Who can read | Who can write |
|---|---|---|
| `profiles` | self; admin; the other party of an active request (name, photo only via a view) | self |
| `vehicles` | owner only. The assigned mechanic gets the vehicle and registration through `request_counterpart`, not through a policy (D-028) | owner: insert and update on listed columns only; `is_default` changes through `set_default_vehicle` |
| `mechanic_profiles` | owner and admin in Phase 2. Public fields of approved, online rows are exposed by `nearby_mechanics` in Phase 3, not by a table policy (D-020) | no direct write grant: `submit_mechanic_application`, `set_mechanic_online` (owner) and `admin_set_verification` (admin) |
| `mechanic_documents` | owner; admin | no direct write grant: `submit_mechanic_document` (owner) and `admin_review_document` (admin) |
| `service_requests` | client; assigned mechanic; admin. Candidates read `request_candidates.card` instead and can never read this row or the exact location | via RPC only |
| `request_candidates` | the mechanic named in the row; client of the request | via RPC only |
| `request_start_codes` | the client of the request only (not the mechanic) | nobody directly; `accept_request` inserts |
| `messages` | client and assigned mechanic | the same, while the request is active |
| `quotes`, `payments`, `reviews` | parties of the request; admin | via RPC only |
| `emergency_events` | owner; admin | via `log_emergency_event` only |
| `crash_*`, `sms_outbox` | owner; admin | owner |

Phase 1 notes on `profiles` and `sms_outbox` (migration `0002`): users have `select` on `profiles` and `update` on only seven columns (`full_name`, `phone`, `phone_verified`, `photo_url`, `emergency_contact_name`, `emergency_contact_phone`, `language`), so `roles` and `is_verified` cannot be edited from the app. The active role changes only through the RPC `set_active_role(new_role)`, which refuses a role the user does not hold. `sms_outbox` allows `select` and `insert` for the owner and `update` of `read` only; admins can read all rows.
| `fuel_prices`, `emergency_numbers`, `places_cache` | everyone signed in | `fuel_prices` and `emergency_numbers` through the audited admin functions; `places_cache` by the seed file only |
| `admin_actions` | admin | RPC only |

Storage: `mechanic-docs` private (5 MB, images only; a mechanic reads, uploads and replaces only inside the folder named with their user id, an admin reads all; Phase 2), `request-media` (Phase 5: private, 5 MB, JPEG, PNG, WebP and audio only; path `<client id>/<request id>/photo.ext` or `voice.ext`; only the client uploads, for their own open request; the client, the assigned mechanic and an admin read; a candidate cannot, so the photo and note unlock at accept), `avatars` public (2 MB; a user writes only in their own folder; bucket and policies exist, the upload screen is deferred, L-012).

### Realtime channels
- Postgres changes: `service_requests` (filters by `client_id`, `mechanic_id` or `id`), `request_candidates` (by `mechanic_id`), `messages` (by `request_id`), `sms_outbox` (by `to_user_id`).
- Broadcast: `loc:{request_id}` with `{role, lat, lng, speed, ts, eta_min, left_km}` every 2 s (the mechanic's message carries the ETA and the distance left, so the client's ETA falls as the marker moves). The channel is public and protected only by the unguessable request id (D-045, L-022). Live location is not written to the database every tick. The mechanic's last known point is saved to `mechanic_profiles` every 15 s.

### Chatbot design
A JSON decision tree in `assets/chatbot/flows.json` (five flows, 41 nodes, 28 tags, 18 rules; approved by the human before it was wired in). A node is `{text, options:[{label, tag?, next}]}` or `{text?, end:{type, ...}}`; an end may also offer `then` options ("I still want a mechanic"). An answer can add a tag. The tags build a triage note `{problem, likely_cause?, symptoms[], flow, source: 'chatbot'}`; rules are checked in order, the first match wins, and its flow must have been visited ("Clicks, no crank" gives "Likely dead battery" and the problem `dead_battery`). The note is stored in `service_requests.triage_note` and the mechanic sees it as chips on the card and the job screen. End types: `create_request` (opens the request builder with the note), `open_fuel_delivery` (petrol or diesel chosen), `open_fuel_stations` (CNG; added in Phase 5, D-052), `open_emergency`, `show_steps`. The tyre-pressure warning light jumps into the flat-tyre flow and an electric car that will not start becomes a towing request. The parser refuses a broken file and a test walks every path (`chatbot_engine_test.dart`). General guidance only, with a line that it does not replace professional help. The Home bubble reads its quick replies from the same file.

### Estimated price range
A Dart constant map in `lib/features/requests/domain/price_estimator.dart` with demo ranges per problem, shown as "Estimate". Values are placeholders the team tunes (the mockup shows Rs 400 to 700 for a dead battery).

### Crash detection design
State machine in `lib/features/crash/domain/crash_detector.dart`: `idle` → `candidate` (acceleration magnitude at or above `threshold_g`) → `confirming` (stillness for `stillness_seconds`) → `countdown` (`countdown_seconds`, big cancel, vibration, sound) → `sos_sent` or `cancelled`. Optional gate: only when speed is at least `min_speed_kmh` (`require_driving`). Presets set the numbers: low, medium, high, custom, and `demo` (low threshold so a firm shake or the Demo Director button triggers it). On `sos_sent`: create an SOS request (problem accident), insert `emergency_events` (source `crash_detect`) and send the trusted-contact SMS to the simulated inbox. Default numbers are tunable heuristics for a prototype, not safety-certified values. It runs only while the app is in the foreground in Drive mode, which is a stated limitation.

As built (Phase 6): the detector takes the g magnitude, the time and the speed as arguments (no clock, no plugin), and a hit has the stillness time plus 10 seconds to be followed by stillness, otherwise it was a drop and the state returns to `idle`. Quiet means within 0.15 g of 1 g. Presets: Low 6.0 g / 8 s still / 30 s countdown / 20 km/h; Medium 4.0 / 6 / 20 / 15; High 3.0 / 4 / 15 / 10; Demo 2.0 / 2 / 10 / no speed gate. Ranges (also enforced by `save_crash_settings`): 1.5 to 10 g, 1 to 15 s, 5 to 60 s, 0 to 120 km/h. In the demo profile the sensor is the simulated impact sensor merged with the real accelerometer (D-072). Test mode runs the same machine with `dryRun`, so the outcome is `test` and nothing is sent. The same contact SMS is sent on an ordinary SOS when the setting is on. Diagram: `docs/blackbook/diagrams/crash-state-machine.mmd`.

### Demo Director
Hidden panel (`/demo`, long-press the logo). Sections:
- **Environment:** simulation profile switch, set simulated position (map tap or preset Pune places), time warp (x1, x5, x10; built in Phase 4, scales the simulated mechanic's speed so the ETA falls faster), escalation timer length, reset and reseed data.
- **Bots:** spawn or remove simulated mechanics, make a bot accept the current request, set a bot's response delay.
- **Triggers:** simulate impact, force "no one accepts", send a fake SMS, mark pending mechanic as submitted.
- **Scenes** (one tap loads accounts, position and data):
  1. Flat tyre on Baner Road (happy path with a bot).
  2. Nobody accepts (escalation to tow or helpline).
  3. Crash on the road (impact, countdown, SOS, contact SMS).
  4. Out of fuel (fuel delivery).
  5. Mechanic onboarding (pending mechanic, admin approves).
- **Presenter checklist** screen listing what to prepare.

Two-device mode works because both devices use the same Supabase project. Bot mode covers one device.

As built (Phase 6): sections are Scenes, Bot, Triggers, Data, Demo accounts and then the Environment controls from Phases 1 and 4 (profile switch, position chips, reduce effects, time warp, escalation interval, Bot accepts, ping, test call, gallery). The **Bot** is a `BotEngine` run by a `BotHost` above the router: with Bot mode on it plays a simulated mechanic through accept, en route (a simulated drive on the job channel), arrived, start, quote and complete by calling `demo_bot_act`, which runs the real RPCs and refuses a non-simulated mechanic (D-074, D-075). Speeds Fast, Normal and Slow; "Force no-accept" makes it hold back. **Preparing a scene** is `demo_reset` (admin only) and then setting the environment, so the same scene twice always starts clean (D-078). The presenter account is a client and an admin at rest and gains the mechanic role in scene 5, which Reset removes (D-076). The demo accounts are created by signing in from the Director with `DEMO_PASSWORD` and then registered by `supabase/seed/demo_accounts.sql` (D-077). The presenter checklist is `/demo/checklist`. The narration, taps, two-phone setup and failure table are in `docs/DEMO_SCRIPT.md`. `admin_stats` and the seeded history (Phase 6 item 6) are not built (D-079).

### Seed data (Pune, `supabase/seed/pune_seed.sql`)
Area centres, checked against OpenStreetMap in Phase 3 (Nominatim reverse geocode of each point, then of each mechanic point): Shivajinagar 18.5308, 73.8474; Kothrud 18.5073, 73.8057 (was 18.5074, 73.8077, which is in Erandwane); Baner 18.5590, 73.7868; Aundh 18.5580, 73.8075; Viman Nagar 18.5679, 73.9143; Kharadi 18.5515, 73.9348; Hadapsar 18.4995, 73.9405 (was 18.5089, 73.9259, a Magarpatta back road 1.9 km from Hadapsar); Swargate 18.5018, 73.8636; Katraj 18.4575, 73.8677; Hinjewadi 18.5912, 73.7389; Wakad 18.5924, 73.7616 (was 18.5978, 73.7600, which is in Tathawade); Pimpri 18.6279, 73.8009; Koregaon Park 18.5362, 73.8940; Deccan 18.5167, 73.8400. The file has 14 simulated mechanics across these, three of them with `offers_fuel_delivery` (Suresh Kale, Farhan Sayyed, Omkar Kulkarni). Mockup characters: client Aarav Kulkarni with Swift MH12 AB 4521, mechanics Rahul Patil (Shivaji Nagar Garage, placed in Aundh next to Baner Road so he is about 1.9 km from the demo position), Imran Shaikh (Baner) and Suresh Kale (Wakad). Mechanic phones are `+91 90000 000NN`, ids are fixed so the seed can run twice. All fictional. About 150 historical completed requests over 30 days for analytics. Three demo accounts (`demo_client`, `demo_mechanic`, `demo_admin`) and one demo presenter account (`demo_presenter`). The presenter is a client and an admin at rest and becomes a mechanic in scene 5 only (D-076); the accounts are not in this file, see `supabase/seed/demo_accounts.sql`.

### Interfaces (screen to data)
- Home: `profiles`, default `vehicles`, `LocationService`, chatbot flows.
- Nearby mechanics: `nearby_mechanics`, `RoutingService` for ETA.
- Live job: `service_requests` stream, `loc:{id}` broadcast, `messages` stream, `quotes`, `payments`.
- Mechanic dashboard: `request_candidates` stream, `service_requests` for the active job, `payments` for the "Today" earnings pill.
- Admin: `mechanic_documents`, `admin_set_verification`, `admin_stats`.

### Folder structure
```
atg/
├── CLAUDE.md  DESIGN.md  BUILD_PLAN.md  PROGRESS.md
├── env/                    dev.example.json (committed), dev.json (gitignored)
├── docs/
│   ├── design/             style-3-glass-haven.html
│   └── blackbook/          BLACKBOOK_PLAN.md, registers, templates, phase-notes/, diagrams/, screenshots/
├── supabase/
│   ├── migrations/         0001_init.sql, 0002_rls.sql, ... (numbered, never edited after merge)
│   ├── seed/               pune_seed.sql
│   └── tests/              *.sql assertions
├── assets/                 fonts/, data/pune_places.json, chatbot/flows.json, images/
├── lib/
│   ├── main.dart  app.dart
│   ├── core/               config/, theme/, router/, models/, services/, utils/, widgets/glass/
│   └── features/           auth, profile, garage, home, map, mechanics, requests, tracking, chat,
│                           chatbot, emergency, fuel, billing, history, crash, glovebox, admin, demo
│                           (each: models/, repository/, providers/, screens/, widgets/, domain/)
├── test/  integration_test/
└── tools/                  fetch_pune_places.dart, screenshot.sh
```

## 7. Build plan
Phases are vertical slices. Each ends runnable and demoable on a device. The build items, done-when checks and the initiation prompt for each are in `BUILD_PLAN.md`. State lives in `PROGRESS.md`.

| Phase | Name | Ends with |
|---|---|---|
| 1 | Foundation, auth and roles | Themed app, services stubbed, Supabase connected, sign-up with simulated OTP, role switch |
| 2 | Client home, garage and mechanic verification | Mockup A, saved vehicles with expiry chips, mechanic approved by admin |
| 3 | Nearby mechanics and request engine | Mockups B and C, SOS and booking, accept, privacy unlock, escalation |
| 4 | Live job, chat and billing | Tracking, ETA, start OTP, chat, quote, payment, PDF invoice, history |
| 5 | Chatbot, emergency, fuel and media | Triage handoff, safe dial tiles, OSM fuel stations, fuel delivery, photo and voice note |
| 6 | Crash detection and Demo Director | Detector with settings, five demo scenes, optional admin analytics |
| 7 | Testing and release | Integration tests, QA checklist, failure drills, a release APK that launches (tag `phase-7a-done`) |
| 8 | Typed-text chatbot and a separate demo console | A chatbot that understands typed text (still no LLM), the demo tools moved out of the app into an HTML console, three rehearsals and backup recordings. Plan: `docs/PHASE_8_PLAN.md` |
| 9 | Blackbook assembly | Final report from the notes, registers, diagrams and results (was 7b) |

## 8. Quality
- **Testing strategy:** Unit tests for pure logic (ranking, haversine, price estimator, triage rules, crash state machine, `SimMover`, escalation timing). Widget tests for glass widgets and key screens using fake services through Riverpod overrides. `integration_test` for the happy path and the escalation path. SQL tests in `supabase/tests/` for RPC rules (accept is atomic, privacy unlock, state transitions, RLS). Manual QA checklist in Phase 7a.
- **Error handling and logging:** Repositories return typed results. Screens show a calm glass error card with a retry. One `log()` helper writes to console in debug. No silent catches.
- **Security and privacy:** No secrets in git. `SUPABASE_URL` and `SUPABASE_ANON_KEY` come from `env/dev.json` through `--dart-define-from-file`. The service-role key is never used in the app. RLS protects data. Documents are uploaded as dummy images in the demo. The client's exact location is hidden from candidates until accept.
- **Performance targets:** Home to map under 2 s on the demo phone. Live location updates smooth at 2 s intervals. Blur surfaces limited per screen.

## 9. Risks and mitigations
| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Glass blur is slow over a live map | Medium | Medium | Few blurred surfaces, `reduceEffects` fallback, test on the real demo phone in Phase 1 |
| OSRM, Overpass or OSM tiles unavailable during demo | Medium | High | Offline fallbacks (straight line, cached places JSON), open Pune areas once on venue Wi-Fi, tile URL in config |
| OSM tile usage policy | Low | Medium | Set a proper user agent, light use, consider another tile source if usage grows |
| Supabase free project paused | Medium | High | Open the dashboard the day before, keep a database export |
| Realtime lag on venue Wi-Fi | Medium | Medium | Bot mode on one device, mobile hotspot backup |
| RLS mistakes leak or block data | Medium | High | SQL tests per policy, test with two accounts |
| Emulator has no real accelerometer | High | Low | `SimulatedImpactSensor`, test real sensor on a phone |
| Android permissions (location, mic, camera) interrupt the demo | Medium | Medium | Grant on the demo phone in advance, checklist in the Demo Director |
| Scope creep | High | High | Tiers in section 3, Cut list in CLAUDE.md, Should items only after Must is green |
| Time and chat limits | Medium | Medium | Phases fit one chat each, `PROGRESS.md` resumes any session |

## 10. Future directions
Real OTP and payments, push notifications, more cities, iOS, mechanic ratings moderation, favourites and multilingual support. See the Later list in section 3.

## 11. Blackbook support
The blackbook is written from notes captured during the build, not from memory afterwards. Every phase writes a phase note, appends to the registers (references, test cases, decisions, screenshots, limitations) and keeps diagram sources. See `docs/blackbook/BLACKBOOK_PLAN.md`.
