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

Types: Simulated, Cut, Fragile, Heuristic.
