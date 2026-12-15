# Decision register

One row per design choice that an examiner could ask "why" about. Keep each cell to a line or two.

| ID | Phase | Decision | Alternatives considered | Reason | Consequences |
|---|---|---|---|---|---|
| D-001 | 1 | Flutter for the app | React Native | One codebase, strong animation and blur support for Glass Haven, `flutter_map` for OpenStreetMap | Dart language to learn |
| D-002 | 1 | Supabase for all backend needs, no custom server | Spring Boot, Firebase | Postgres, auth, storage and realtime in one place, fewer moving parts | Business rules written as SQL functions |
| D-003 | 1 | Supabase Realtime instead of Firebase for live data | Firebase RTDB | One data store and one security model | Firebase stays optional behind `RealtimeService` |
| D-004 | 1 | Simulated location, SMS, OTP, payment and fuel delivery behind interfaces | Real services | Indoor demonstration, no keys or fees, easy to swap | Each simulated part is listed in `limitations.md` |
| D-005 | 1 | Direct phone calling only | In-app or masked calling | No telephony infrastructure needed | Real numbers visible to the other party in live mode |
| D-006 | 1 | Use the official `material_ui` package instead of `package:flutter/material.dart` | Keep the deprecated import | Flutter 3.50.3 deprecates the Material library inside the framework; `material_ui` is published by flutter.dev | One extra dependency; imports differ from older tutorials |
| D-007 | 1 | Users may only update seven profile columns, through column-level grants; role changes go through the `set_active_role` RPC | Row-level policy only | RLS alone cannot stop a user editing `roles` or `is_verified`; column grants close that hole | Adding an editable column needs a new migration |
| D-008 | 1 | The simulated OTP is generated and checked in the app, and written to `sms_outbox` | Server-side check by RPC | Matches the "simulated SMS" scope and keeps the flow simple | `phone_verified` can be set by the user, listed in `limitations.md` L-004 |
| D-009 | 1 | `is_admin()` and `set_active_role()` are SECURITY DEFINER and executable by signed-in users | Avoid SECURITY DEFINER | `is_admin()` must read `profiles` without recursive RLS; both use `set search_path = ''` and check `auth.uid()` | Supabase security advisor shows two WARN lines, reviewed and accepted |
| D-010 | 1 | Ship an in-code `AtgLogo` mark instead of bundling the supplied logo PNG | Bundle the 1.2 MB logo | The supplied logo is dark teal on black, which clashes with Glass Haven; the PNG would also add 1.2 MB | Replace if the college requires the official logo |
| D-011 | 1 | Add only the packages Phase 1 uses; the rest of the CLAUDE.md list is added in the phase that needs it | Add all up front | Smaller Android build and faster analysis; each package is still vetted now | Package list in `references.md` grows by phase |
| D-012 | 1 | Pass the key to `Supabase.initialize` as `publishableKey` (the `dev.json` key name stays `SUPABASE_ANON_KEY`) | `anonKey` | `anonKey` is deprecated in supabase_flutter 2.18.5; legacy anon JWT still works as the value | Switching to the new `sb_publishable_` key is a config change only |
| D-013 | 1 | `/map/spike` and `/gallery` and `/demo` are reachable in every state | Gate the map behind login | Lets the presenter and developer check the map and widgets without an account | Spike screens are removed or gated in Phase 3 |
| D-014 | 1 | Kotlin incremental compilation is off (`android/gradle.properties`) | Leave it on | The project is on D: and the pub cache on C:, which breaks the incremental cache on Windows (build failed once) | Slightly slower Android builds |
| D-015 | 1 | Keep the real backdrop blur on by default; keep the reduce-effects switch as the fallback | Default to the opaque fallback | Measured on the demo phone (Samsung SM-S936B) over the map: 5.3 ms average and 2% slow frames with blur, 2.8 ms and 0% without (TC-P1-014) | Re-measure on weaker phones before the final demo |
| D-016 | 1 | The inbox reloads once its Realtime subscription is confirmed, and every 5 s if Realtime fails | Trust the Realtime stream alone | A code inserted while Realtime was cold-starting was never delivered (TC-P1-015) | Slightly more reads; no missed codes |
