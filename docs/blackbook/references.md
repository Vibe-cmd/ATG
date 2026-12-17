# References register

Add a row the moment you use any library, API, dataset, tutorial, document or tool. Never invent an entry. Record the access date. The blackbook reference list is built from this file.

| ID | Type | Name | URL | Version or access date | Licence | Used for | Phase |
|---|---|---|---|---|---|---|---|
| R-001 | Platform | Flutter | https://flutter.dev | 3.50.3 stable, Dart 3.14.3 (checked 2026-12-15) | BSD-3 | App framework | 1 |
| R-002 | Platform | Supabase | https://supabase.com/docs | hosted project, region eu-central-1 (accessed 2026-12-15) | see docs | Database, auth, storage, realtime | 1 |
| R-003 | Data | OpenStreetMap | https://www.openstreetmap.org/copyright | tile.openstreetmap.org (accessed 2026-12-15) | ODbL (attribution required) | Map tiles and place data | 1 |
| R-004 | Package | material_ui | https://pub.dev/packages/material_ui | 1.14.0, published 2026-12-14, publisher flutter.dev | BSD-3 | Material widgets (Flutter 3.50 deprecates `package:flutter/material.dart`) | 1 |
| R-005 | Package | flutter_riverpod | https://pub.dev/packages/flutter_riverpod | 3.5.0, published 2026-11-06, publisher dash-overflow.net | MIT | State management, no codegen | 1 |
| R-006 | Package | go_router | https://pub.dev/packages/go_router | 18.2.1, published 2026-12-14, publisher flutter.dev | BSD-3 | Routing and role redirect | 1 |
| R-007 | Package | flutter_map | https://pub.dev/packages/flutter_map | 8.4.0, published 2026-12-01, publisher fleaflet.dev | BSD-3 | OpenStreetMap map widget | 1 |
| R-008 | Package | latlong2 | https://pub.dev/packages/latlong2 | 0.10.1, published 2026-04-27, publisher femtopedia.de | Apache-2.0 | Coordinates for the map | 1 |
| R-009 | Package | supabase_flutter | https://pub.dev/packages/supabase_flutter | 2.18.5, published 2026-12-11, publisher supabase.io | MIT | Supabase client (auth, RPC, realtime) | 1 |
| R-010 | Package | url_launcher | https://pub.dev/packages/url_launcher | 6.3.3, published 2026-10-02, publisher flutter.dev | BSD-3 | Live dialer implementation (never used in demo profile) | 1 |
| R-011 | Package | mocktail | https://pub.dev/packages/mocktail | 1.0.5 (dev), published 2026-04-10, publisher felangel.dev | MIT | Test doubles | 1 |
| R-012 | Package | flutter_lints | https://pub.dev/packages/flutter_lints | 6.0.0 (dev) | BSD-3 | Lint rules | 1 |
| R-013 | Design | Plus Jakarta Sans | https://fonts.google.com/specimen/Plus+Jakarta+Sans | static TTFs 400, 500, 600, 700, 800, from `requirements/` zip | SIL OFL 1.1 (`assets/fonts/OFL.txt`) | App typeface, bundled | 1 |
| R-014 | Design | Glass Haven mockup | `docs/design/style-3-glass-haven.html` | project file | project | UI reference for tokens and widgets | 1 |
| R-015 | Package | geolocator | https://pub.dev/packages/geolocator | 14.2.0, published 2026-12-07, publisher baseflow.com | MIT | Live location implementation: permission, one-off fix, position stream (not used in demo profile) | 2 |
| R-016 | Package | image_picker | https://pub.dev/packages/image_picker | 1.2.4, published 2026-10-06, publisher flutter.dev | BSD-3 | Live gallery and camera source for mechanic documents and selfie (demo profile uses bundled sample images) | 2 |
| R-017 | Design | ATG logo | `requirements/ATG-logo.png` (cropped copy at `assets/images/atg_logo.png`) | supplied by the project owner | project | Official app logo on splash, welcome, sign-up and launcher icon | 2 |
| R-018 | Tool | PGlite (`@electric-sql/pglite` 0.6.3) | https://pglite.dev | installed only in a scratch folder, not a project dependency | Apache-2.0 | Ran the SQL migrations and SQL tests locally before they went to the hosted project | 2 |
| R-019 | Tool | embedded-postgres (npm, 17.5.0-beta.15) | https://www.npmjs.com/package/embedded-postgres | installed only in a scratch folder, not a project dependency | PostgreSQL licence and MIT | Real PostgreSQL 17 on Windows for the parallel accept test | 3 |
| R-020 | Tool | pg (npm, 8.23.1) | https://node-postgres.com | scratch folder only | MIT | Several simultaneous database connections for the parallel accept test | 3 |
| R-021 | API | OSRM public demo server | https://project-osrm.org | `router.project-osrm.org`, `route/v1/driving`, accessed in code only in the live profile | BSD-2 (software); demo server for light use | Road route and ETA behind `RoutingService`, with a straight-line fallback | 3 |
| R-022 | API | Nominatim reverse geocoding | https://nominatim.org/release-docs/latest/api/Reverse/ | public instance, 28 requests on 2026-12-16, generic user agent, no personal data sent | ODbL data | One-off check that each seed coordinate lies in its own locality | 3 |
| R-023 | Data | Highway helpline 1033 | https://nhai.gov.in | National Highways Authority of India helpline number, as listed in DESIGN.md | public information | Offered as "Call highway helpline 1033" when nobody answers; never dialled in the demo profile | 3 |
| R-024 | Package | pdf | https://pub.dev/packages/pdf | 3.13.1, vetted in Phase 1 (repository github.com/DavBfr/dart_pdf), added to `pubspec.yaml` in Phase 4 | Apache-2.0 | Builds the one-page invoice (`lib/core/utils/invoice.dart`) | 4 |
| R-025 | Package | printing | https://pub.dev/packages/printing | 5.15.1, vetted in Phase 1 (repository github.com/DavBfr/dart_pdf), added in Phase 4 | Apache-2.0 | Shows the invoice with the system print and share sheet (`InvoicePill`) | 4 |
| R-026 | Package | record | https://pub.dev/packages/record | 7.2.0, vetted in Phase 1 and re-checked 2026-12-16: publisher cow-level.ovh, 160 of 160 pub points, about 1.9 million downloads | BSD-3 | Records the voice note on the live profile (`LiveVoiceRecorder`); needs the `RECORD_AUDIO` permission | 5 |
| R-027 | Package | audioplayers | https://pub.dev/packages/audioplayers | 6.8.1, vetted in Phase 1 and re-checked 2026-12-16: publisher blue-fire.xyz, 150 of 160 pub points, about 2.1 million downloads | MIT | Plays a voice note from memory (`AudioplayersVoicePlayer`) | 5 |
| R-028 | API | Overpass API | https://overpass-api.de | Endpoints overpass-api.de and overpass.kumi.systems, used 2026-12-16 | Data under ODbL (attribution shown on the stations and hospital maps); free public service, no key | Fetches fuel stations, chargers and hospitals once for the bundled list, and on the live profile at run time. The User-Agent is generic (`com.atg.anytimegarage (diploma project)`) | 5 |
| R-029 | Data | Indian emergency numbers 112, 108, 100, 101 | none checked | Entered from general knowledge on 2026-12-16, **not verified against an official source** | public information | Seed rows of `emergency_numbers`. 108 is shown as Maharashtra's ambulance number. The human is asked to confirm them before the demo | 5 |
| R-030 | Package | sensors_plus | https://pub.dev/packages/sensors_plus | 7.1.1 (`pubspec.lock`), vetted in Phase 1, added in Phase 6 | BSD-3 | The accelerometer stream for crash detection (`AccelerometerCrashSensor`) | 6 |
| R-031 | Package | fl_chart | https://pub.dev/packages/fl_chart | 1.3.2 (`pubspec.lock`), vetted in Phase 1, added in Phase 6 | MIT | The live g-force graph in crash test mode (`GForceChart`) | 6 |

All the packages vetted in Phase 1 are now in the table. (image_picker moved into the table in Phase 2; pdf and printing in Phase 4; record and audioplayers in Phase 5; sensors_plus and fl_chart in Phase 6.)

Types: Platform, Package, API, Data, Documentation, Paper, Tool, Design.
