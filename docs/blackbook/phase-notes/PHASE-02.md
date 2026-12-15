---
phase: 2
name: Client home, garage and mechanic verification
status: draft          # becomes final after the human applies the migrations and the hand tests pass
dates: 2026-12-15 to 2026-12-15
maps_to_chapters: [3, 4, 5]
---

# Phase 2 — Client home, garage and mechanic verification

## 1. Objective
Give the Client a Home screen that matches mockup A and knows their vehicle and area, let them keep vehicles with insurance, PUC and service dates, and let a mechanic register and be approved by an admin before they can go online. This serves the core job: a request in Phase 3 can only reach mechanics the admin has verified, and the vehicle is already saved so nobody types a plate during a breakdown.

## 2. What was built
| Module | Purpose | Main files |
|---|---|---|
| Home | Greeting and avatar, default-vehicle chip with area text and Live badge, SOS hold, four-tile dock, chatbot bubble with quick replies | `lib/features/home/` |
| Garage | List, add, edit, delete, make default; expiry chips | `lib/features/garage/`, `lib/core/utils/expiry.dart`, `lib/core/models/vehicle.dart` |
| Live map | Marker, recenter, address pill, tap-to-move and area chips (simulated); geolocator path for the live profile | `lib/features/map/`, `lib/core/services/location_service.dart`, `location_providers.dart` |
| Mechanic registration | Four-step wizard, status screens (pending, needs changes, suspended, approved with online switch), resubmit | `lib/features/mechanic/` |
| Admin verification | Queue with filters and counts, detail with per-document review and approve, reject, suspend, reinstate | `lib/features/admin/` |
| Repositories and providers | Vehicle, mechanic and admin repositories returning typed results, failure mapper | `lib/core/services/*_repository.dart`, `failure_mapper.dart`, `garage_providers.dart`, `mechanic_providers.dart` |
| Document images | Bundled samples in demo, gallery and camera in live | `lib/core/services/document_image_source.dart`, `assets/images/` |
| Official logo | Supplied ATG logo on splash, welcome, sign-up and the launcher icon | `lib/core/widgets/atg_logo.dart`, `assets/images/atg_logo.png`, `android/app/src/main/res/mipmap-*` |
| Profile links | My garage, SMS inbox, Become a mechanic, Demo menu | `lib/features/profile/` |

## 3. How it works
- **Home area text.** `LocationController` listens to `LocationService` (simulated or live), and `areaLabel(point)` returns the nearest of the listed Pune localities, or "Outside Pune" beyond 20 km. The Live badge follows the location status.
- **Garage.** The app only sends the editable columns; the database normalises the plate, makes the first vehicle the default, refuses a duplicate plate per owner and promotes the oldest vehicle when the default is deleted. Expiry chips are computed in code (`expiryOf`): amber within 30 days, red when past.
- **Mechanic verification** (diagram `diagrams/mechanic-verification-activity.mmd`). The client fills four steps. `submit_mechanic_application` stores the details, adds the `mechanic` role and sets `verification = pending`; `submit_mechanic_document` records each file (uploaded first to `mechanic-docs/<user id>/<type>.<ext>`). The admin opens the queue, reviews each document through signed links, and may approve the mechanic only when the government ID, trade certificate and selfie are approved. Reject and suspend need a reason that the mechanic sees. Every action is written to `admin_actions`. Only an approved mechanic can switch the online toggle on (`set_mechanic_online`).

```text
admin_set_verification(mechanic, verdict, reason):
  require admin; verdict != 'pending'
  if verdict in (rejected, suspended) require reason
  if verdict == approved: require govt_id, trade_cert, selfie approved
  if verdict == rejected: only from pending
  if verdict == suspended: only from approved
  update row; is_online = is_online and verdict == approved
  insert into admin_actions
```

## 4. Data changes
- Migrations: `supabase/migrations/0003_vehicles.sql`, `supabase/migrations/0004_mechanics_admin.sql` (written and tested locally; applied to the hosted project by the human, see `supabase/README.md`).
- Tables: `vehicles`; `admin_actions`, `mechanic_profiles`, `mechanic_documents`. ER fragment in `diagrams/er-diagram.mmd`.
- RLS: `vehicles` owner only; `mechanic_profiles` and `mechanic_documents` readable by the owner and admin; `admin_actions` readable by admin. No direct insert or update grant on the mechanic tables (D-019).
- RPC functions: `set_default_vehicle`, `submit_mechanic_application`, `submit_mechanic_document`, `admin_review_document`, `admin_set_verification`, `set_mechanic_online`.
- Storage: `mechanic-docs` private, 5 MB, images; policies by user-id folder and admin read. `avatars` public, 2 MB (no upload screen yet, L-012).

## 5. Screens
| Route | Purpose | Screenshot IDs |
|---|---|---|
| `/home` | Client Home and SOS | S-P2-01 |
| `/garage`, `/garage/vehicle/:id` | Garage and vehicle form | S-P2-02 |
| `/map/live` | Live location | S-P2-03 |
| `/m/onboarding` | Mechanic registration wizard | S-P2-04 |
| `/m/dashboard`, `/m/profile` | Mechanic status and online switch | S-P2-06 |
| `/a/queue`, `/a/mechanic/:id` | Admin verification | S-P2-05 |

### Home against mockup A: differences kept
1. The greeting follows the real time of day.
2. The area text names the locality ("Baner, Pune"), not a road, and says "Outside Pune" beyond 20 km.
3. The Live badge reflects the location status (Live, Locating, Location off, Allow location) and opens the map.
4. The Call tile dials the trusted contact through `DialerService` (a fake call sheet in demo) or asks to add one.
5. All quick replies open `/chatbot?start=<id>`; the first chip is highlighted as in the mockup. The chatbot arrives in Phase 5.
6. SOS hold goes to `/request/new`, which arrives in Phase 3 (a "coming soon" page until then).
7. The layout adapts to the screen (the SOS scales down on short screens, with a scroll fallback) instead of fixed pixel positions.
8. No fake status bar or notch.
9. A red dot on the avatar shows unread SMS instead of an inbox tile.
10. The Phase 1 toolbox tiles are gone; the inbox and demo menu moved to the profile screen.
11. No logo on Home (it is on splash, welcome and sign-up); the demo menu opens by long-press on the logo or from Profile.
12. An empty garage shows "Add your vehicle".

## 6. Design decisions
D-017 amber token; D-018 official logo; D-019 writes only through RPCs; D-020 no public mechanic read yet; D-021 sample images in demo; D-022 tap-to-move map; D-023 role added on submit; D-024 SQL verified locally then applied by the human; D-025 error codes 55000 and 22023.

## 7. Tests
| Test ID | What it proves | Result |
|---|---|---|
| TC-P2-001 to 008 | Expiry, vehicle and mechanic models, live location with a fake plugin, area text, validators, failure mapper, sample images, route guard | Pass |
| TC-P2-009 to 012 | Garage, Home area text, mechanic registration and admin verification flows on a fake backend | Pass |
| TC-P2-013 to 015 | `0003` (7 checks) and `0004` (11 checks) on a local PostgreSQL engine; mutation checks show the tests fail when privacy is broken | Pass (local) |
| TC-P2-016 | The same SQL tests on the hosted project | Not run (human step) |
| TC-P2-017 | Phone check before the migrations were applied | Partial, two layout bugs found |
| TC-P2-018 | Done-when on the phone with the real backend | Not run |

Summary when written: 183 Dart tests pass (up from 118; 65 added in Phase 2) and `flutter analyze` and `dart format` are clean; 18 SQL checks pass locally; no integration tests yet (Phase 7).

## 8. Issues and fixes
| Symptom | Cause | Fix |
|---|---|---|
| SQL tests could pass by accident | A rule refusal and a test failure both raised `P0001` | Business-rule errors use errcode `55000`; tests catch that code only (D-025) |
| Migration 0004 file corrupted with CRLF after a scripted rewrite | Text-mode write on Windows | Converted back to LF; later edits wrote bytes unchanged |
| `set_default_vehicle` undone by the update trigger | Trigger reset `is_default` on every update | Removed; column grants already block direct edits |
| Chips row overflowed by 10 px on the mechanic dashboard | `Row` of two chips on a 320 px content width | `Wrap` |
| Registration error card filled the screen, no Back button (found on the phone) | Card placed directly in the scaffold body | List with a Back pill above the card |
| OpenStreetMap credit hidden behind the map card (found on the phone) | Card placed at the very bottom | Card lifted 18 px |
| Home dock labels nearly touched on the phone | Fixed-size labels in quarter-width cells | `FittedBox` with padding |
| Profile test could not find fields after the Home change | Fields moved below the new link cards | Tests scroll to the field first |

## 9. References used
R-015 geolocator, R-016 image_picker, R-017 ATG logo, R-018 PGlite (local test tool, not a dependency).

## 10. Simulated parts and limitations
L-009 documents are dummy images in demo; L-010 verification is by eye; L-011 hosted SQL result pending; L-012 no avatar upload; L-013 pin is tapped, not dragged; L-014 area text is nearest locality. Updated: L-001 (live location built), L-008 (logo resolved).

## 11. Code excerpts worth quoting
| File and lines | Why it is worth showing |
|---|---|
| `supabase/migrations/0004_mechanics_admin.sql`, `admin_set_verification` | Business rules and the audit log in one RPC |
| `supabase/tests/0004_mechanics_admin.test.sql` | Privacy tests: a mechanic cannot change their own status, others cannot read the documents |
| `lib/core/utils/expiry.dart` | Pure date logic behind the "expires in N days" chips |
| `lib/core/router/route_guard.dart` | Pure redirect function, unit-tested |

## 12. Open items for the human
1. Apply migrations 0003 and 0004 and run both SQL tests (`supabase/README.md`), then paste the two results.
2. Make your account admin (SQL in `supabase/README.md`) and check the Storage buckets and policies.
3. Run the hand tests in `PROGRESS.md`, then capture S-P2-01 to S-P2-06 with the commands in `screenshots-log.md`.
4. Change this note's status to final and fill TC-P2-016 to 018 when done.
