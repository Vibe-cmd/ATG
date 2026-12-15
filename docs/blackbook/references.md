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

Packages vetted on pub.dev in Phase 1 but not yet added (added in their own phase): sensors_plus 7.1.1, fl_chart 1.3.2, pdf 3.13.1, printing 5.15.1, record 7.2.0, audioplayers 6.8.1. (image_picker moved into the table in Phase 2.) Their rows move into the table above when they are added.

Types: Platform, Package, API, Data, Documentation, Paper, Tool, Design.
