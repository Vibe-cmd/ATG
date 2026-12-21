# CLAUDE.md

## Project
ATG (Anytime Garage) — an Android app (Flutter + Supabase) that connects stranded drivers to nearby verified mechanics and emergency services, with live location, chat and a tracked job. One app, three roles (Client, Mechanic, Admin) via a role switch. Final-year diploma project, demonstrated indoors in Pune with simulated location, SMS, payment and fuel delivery.
Core job: get a stranded driver to "a verified mechanic accepted and is on the way" in under a minute.
Full design: `DESIGN.md`. Phase tasks and prompts: `BUILD_PLAN.md`. Live state: `PROGRESS.md`. UI reference: `docs/design/style-3-glass-haven.html` (Glass Haven).

## Start of every session
1. Read `PROGRESS.md`, then this file, then the current phase in `BUILD_PLAN.md`. Read `DESIGN.md` sections the phase needs.
2. Work only on the phase named in `PROGRESS.md` ("Current phase"), unless the human says otherwise.
3. If the repo state disagrees with `PROGRESS.md`, trust the repo, fix `PROGRESS.md`, and tell the human.

## Stack
- Dart and Flutter (stable), Android only. Riverpod (no codegen), go_router, flutter_map + latlong2 (OpenStreetMap), supabase_flutter, sensors_plus, fl_chart, pdf + printing.
- Supabase hosted project: Postgres, Auth (email + password), Storage, Realtime. No custom server.
- Tests: flutter_test, mocktail, integration_test, plain SQL tests in `supabase/tests/`. Lint: flutter_lints.

## Commands
```bash
flutter pub get
flutter run --dart-define-from-file=env/dev.json
flutter analyze
dart format .
flutter test
flutter test integration_test --dart-define-from-file=env/dev.json   # needs a device or emulator
flutter build apk --release --dart-define-from-file=env/dev.json
supabase db push                                                     # optional; else paste migrations into the Supabase SQL editor in order
adb exec-out screencap -p > docs/blackbook/screenshots/S-P0-01.png   # blackbook screenshots
```
`env/dev.json` holds `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SIM_PROFILE` (`demo` or `live`). Never commit it. Keep `env/dev.example.json` current.

## Repository layout
```
CLAUDE.md DESIGN.md BUILD_PLAN.md PROGRESS.md   root documents
env/        dart-define files
docs/       design mockup and blackbook/ (notes, registers, diagrams, screenshots)
supabase/   migrations/ (numbered SQL), seed/, tests/
assets/     fonts, data/pune_places.json, chatbot/flows.json
lib/core/   config, theme, router, models, services (interfaces + sim/live impls), widgets/glass
lib/features/<name>/   models, repository, providers, screens, widgets, domain
test/  integration_test/  tools/
```

## How to work
1. Build phases in order (Phase 1 to 9). Finish and verify one phase before starting the next.
2. Work in small vertical steps. After each step run `flutter analyze` and `flutter test`, and run the app on a device or emulator when UI changed.
3. A phase is done only when its acceptance checks in `BUILD_PLAN.md` pass and analyze and tests are green.
4. Add or update tests with every feature: pure logic gets unit tests, each RPC gets a SQL test, each key screen gets a widget test with fake services.
5. Close out every phase with the checklist in `BUILD_PLAN.md` ("Close-out"). It includes the blackbook notes. Do not skip it.

## Architecture rules (keep it modular)
- A feature imports only `lib/core`. Never import another feature's screens or providers. Shared models go in `lib/core/models`.
- Every outside dependency (location, routing, places, OTP, SMS, payment, realtime, sensor, dialer) is an interface in `lib/core/services/` with a simulated and a live implementation. Providers choose by `AppConfig.simProfile`.
- Business rules live in Postgres RPC functions (`supabase/migrations`), not in widgets. The app calls RPCs through repositories.
- Migrations are append-only. Never edit a migration after it has been applied. Add a new numbered file.
- RLS is on for every table from the first migration. New table means new policies and a SQL test.

## Conventions
- Files `snake_case.dart`, classes `PascalCase`, providers `somethingProvider`. One screen per file in `screens/`.
- Use the Glass Haven tokens in `lib/core/theme/` and the widgets in `lib/core/widgets/glass/`. No hard-coded colours, radii or font sizes in screens. Plus Jakarta Sans is bundled in `assets/fonts/`.
- Every action is a pill. Hold SOS for 1.5 s. Swipe to accept. Keep blurred surfaces few per screen and respect the `reduceEffects` flag.
- Errors: repositories return typed results, screens show a glass error card with retry. No empty `catch`.
- Config and secrets: read through `AppConfig` from dart-define values. No keys in code. The Supabase service-role key is never used in the app.
- Commits: small, imperative, prefixed with the phase (`P5: add accept_request RPC`).

## Simulation rules
- In `demo` profile, `DialerService` must be `DemoDialer`. Never dial a real number, including 112 and 108, in demo mode.
- Seed people, phones and plates are fictional. Do not add real personal data.
- Simulated features are labelled in the UI ("Demo") only where it helps the presenter. Do not add warning banners that spoil the demo look.
- Every simulated piece must be replaceable: implement the live version as a stub that throws `UnimplementedError` if it is not built.

## Scope guardrails — do not build
These were deliberately cut (reasons in `DESIGN.md` section 3). Do not add them, even partially, without the human asking:
- A custom backend server or microservices.
- In-app, VoIP or masked calling.
- A real payment gateway, real SMS or real push notifications.
- An AI or LLM chatbot. The chatbot is a rule-based decision tree.
- A separate admin web app. Admin is a role inside the app.
- Mechanic wallets, payouts, commissions, a parts marketplace, social features.
- Background location services, offline-first sync, multi-city support, iOS.
- Real ambulance or police dispatch integration.
Also avoid: new top-level folders, state management other than Riverpod, and any new dependency without a stated reason. Before adding a package, check pub.dev for publisher, last release and maintenance, and record it in `docs/blackbook/references.md`.

## Ask before
- Changing the stack, database schema shape (beyond the current phase's migrations), folder structure or phase order.
- Adding a paid service or a significant dependency.
- Anything touching auth, user data deletion or storage policies.
- Marking a Should or Stretch feature as dropped.

## Definition of done (every task)
- [ ] Feature works end to end on a device or emulator
- [ ] Tests added or updated and passing
- [ ] `flutter analyze` and `dart format` clean
- [ ] No secrets, debug prints or dead code committed
- [ ] `DESIGN.md` updated if behaviour or design changed
- [ ] `PROGRESS.md` updated

## Blackbook protocol (runs alongside the build)
The blackbook is assembled from notes written during the build. Details: `docs/blackbook/BLACKBOOK_PLAN.md`. As you work:
- Record facts, not prose: what was built, why, how it was tested, what went wrong. Never invent results, test outcomes or references. If you did not run it, say "not run".
- Append to the registers the moment something happens, not at the end: `references.md` (every library, API, dataset, doc used, with URL and licence), `decisions.md` (a choice with alternatives and reason), `test-cases.md` (ID, input, expected, actual, status), `screenshots-log.md` (what to capture, filename, blackbook figure), `limitations.md` (anything simulated, cut or fragile).
- At the end of each phase write `docs/blackbook/phase-notes/PHASE-XX.md` from `docs/blackbook/templates/phase-note.md`.
- When a design diagram changes (ER, DFD, use case, sequence, activity, class), update its Mermaid source in `docs/blackbook/diagrams/`.
- Screenshots are taken by the human or with `adb`. List them in `screenshots-log.md` with the exact filename.

## Session close-out
Before ending any session: update `PROGRESS.md` (status, what changed, next action, blockers) and the blackbook registers. If the phase is not finished, write the exact next step so a fresh chat can resume.
