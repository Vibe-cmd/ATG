# Supabase notes

Hosted free project, no custom server. Filled in as phases add steps.

## Migrations
Numbered SQL files in `migrations/`. Apply in order, either with the Supabase CLI (`supabase db push`, after `supabase link`) or by pasting each file into the dashboard SQL editor. Never edit a file after it has been applied. Add a new number instead.

| File | Phase | Contents |
|---|---|---|
| `0001_core_enums.sql` | 1 | Enums, `ping()` (applied 2026-12-15) |
| `0002_profiles_auth.sql` | 1 | `profiles`, sign-up trigger, `sms_outbox`, `set_active_role()`, column grants (applied 2026-12-15) |
| `0003_vehicles.sql` | 2 | `vehicles`, one default per owner, `set_default_vehicle()` (apply by hand, see below) |
| `0004_mechanics_admin.sql` | 2 | `mechanic_profiles`, `mechanic_documents`, `admin_actions`, buckets `mechanic-docs` and `avatars` with their storage policies, mechanic and admin RPCs (apply by hand, see below) |
| `0005_nearby.sql` | 3 | `haversine_km`, `nearby_mechanics` and its ranking helper (apply by hand, see below) |
| `0006_requests.sql` | 3 | `service_requests`, `request_candidates`, `request_start_codes`, the request RPCs (`create_request`, `accept_request`, `decline_request`, `escalate_request`, `cancel_request`, `set_request_status`, `request_counterpart`, `demo_bot_act`) (apply by hand, see below) |
| `0007_messages_job.sql` | 4 | `messages`, `send_message`, `mark_messages_read`, `verify_start_otp` (with the 5-try lock), `save_mechanic_position` (apply by hand, see below) |
| `0008_billing.sql` | 4 | `quotes`, `payments`, `reviews`, `propose_quote`, `respond_quote`, `pay_request`, `submit_review`, `job_history`, `mechanic_earnings_today`, and the new `set_request_status` rule (apply by hand, see below) |
| `0009_emergency_places.sql` | 5 | `emergency_numbers` (seeded 112, 108, 100, 101, 1033), `emergency_events` and `log_emergency_event`, `places_cache`, `admin_set_emergency_number`; adds `general` to `emergency_kind_t` (apply by hand, see below) |
| `0010_fuel_media.sql` | 5 | `fuel_prices` (demo rates) and `admin_set_fuel_price`, `create_fuel_request`, `fuel_rate` and `fuel_fee` on `service_requests`, the fixed-price rule (replaces `set_request_status`), the `request-media` bucket with its policies and `attach_request_media` (apply by hand, see below) |
| `0011_revoke_fuel_trigger_execute.sql` | 5 | one `revoke` on the fuel quote trigger helper, found by the security advisor (already applied) |
| `0012_crash.sql` | 6 | `crash_settings`, `crash_events`, `save_crash_settings`, `log_crash_event` (`BUILD_PLAN.md` still calls it 0011). Applied to the hosted project on 2026-12-21 |
| `0013_demo.sql` | 6 | `demo_registry`, `demo_seed`, `demo_reset`, and `demo_bot_act` (replaces the 0006 two-argument version) (`BUILD_PLAN.md`: 0012). Applied to the hosted project on 2026-12-21 |
| `0014_admin_stats.sql` | 6 (optional, **not built**) | `admin_stats` (`BUILD_PLAN.md`: 0013). Phase 6 item 6 was left out on purpose |

## Dashboard settings to change by hand
- Authentication, Sign In / Providers, Email: turn off "Confirm email" and press Save changes (Phase 1). To check it took effect, the public settings endpoint must report `mailer_autoconfirm: true`: `GET <SUPABASE_URL>/auth/v1/settings` with the `apikey` header. With it on, sign-up fails with `over_email_send_rate_limit` after a couple of tries.
- Supabase rejects addresses on `example.com` (`email_address_invalid`); use another domain for test accounts.
- Storage: buckets are created by migrations (Phases 2 and 5). Phase 2 steps are below.
- Before the demo: open the project dashboard the day before, because free projects can pause when idle.

## Making an account admin (Phase 2)
Run in the SQL editor, replacing the email:
```sql
update profiles set roles = array['client','admin']::role_t[] where email = 'you@example.com';
```
Sign out and in again (or pull to refresh on the profile screen) and the role switch shows **Admin**. Never ship the service-role key in the app.

## Applying the Phase 2 migrations
1. Open the project dashboard, **SQL Editor**, **New query**.
2. Paste the whole of `migrations/0003_vehicles.sql`, press **Run**, expect "Success. No rows returned".
3. Do the same for `migrations/0004_mechanics_admin.sql`. Run them in this order and each only once.
4. Paste `tests/0003_vehicles.test.sql`, run it, expect a final row `ALL PASSED`. Then `tests/0004_mechanics_admin.test.sql`, same result. They roll back, so they leave no data behind.

## Applying the Phase 3 migrations and the seed
1. **SQL Editor**, **New query**, paste `migrations/0005_nearby.sql`, **Run**. Then `migrations/0006_requests.sql`. Each once, in this order. They need 0001 to 0004 applied first.
2. Paste `tests/0005_nearby.test.sql`, run it, expect `ALL PASSED`. Then `tests/0006_requests.test.sql`, same. They roll back and leave no data.
3. Paste `seed/pune_seed.sql` and run it. It adds 14 simulated mechanics (online, approved, `is_simulated`), the client Aarav Kulkarni with a Swift, and puts every simulated mechanic back online, so run it again before a demo. It is safe to repeat. Afterwards, in Table editor, `mechanic_profiles` should have 14 rows with `is_simulated` true and 3 with `offers_fuel_delivery`.
4. Realtime: migration 0006 adds `service_requests` and `request_candidates` to the `supabase_realtime` publication. Check under **Database, Publications** that both are listed. If Realtime is off the app polls every 4 s, so it still works, only slower.
5. Mechanic accounts you create yourself still need an admin approval before they receive cards.

## Applying the Phase 4 migrations
1. They need 0001 to 0006 applied first. The hosted project had only 0001 and 0002 on 2026-12-16; 0003 to 0008 and the seed were applied the same day.
2. **SQL Editor**, paste `migrations/0007_messages_job.sql`, **Run**. Then `migrations/0008_billing.sql`. Each once, in this order.
3. Paste `tests/0007_messages_job.test.sql`, run it, expect `ALL PASSED`. Then `tests/0008_billing.test.sql`, same. They roll back and leave no data.
4. Realtime: 0007 adds `messages` and 0008 adds `quotes` and `payments` to the `supabase_realtime` publication. Check under **Database, Publications**. The live location needs nothing: it is a broadcast channel, not a table.

`0007_messages_job.test.sql` (9 checks) covers who reads messages, sending only while the job is active, read marks, the start-code lock and the single-party rule. `0008_billing.test.sql` (12 sections) covers who reads quotes and payments, line validation and server totals, one live quote, the completed rule, one payment per job with the quoted amount, reviews and rating updates, history and earnings. Run locally on 2026-12-16 (all passed, 9 of 9 mutations caught); run on the hosted project on 2026-12-16 (all passed).

Local checks of these files (PGlite and a parallel run on a real PostgreSQL 17) are described in `tools/sql_local/README.md`. They are not a substitute for step 2 on the hosted project.

## Applying the Phase 5 migrations and the places seed
**Already applied to the hosted ATG project on 2026-12-16** (0009, 0010, the seed, and `0011_revoke_fuel_trigger_execute.sql`, one revoke added afterwards). Use these steps only for a fresh project. In the SQL editor, in this order, each once:
1. They need 0001 to 0008 applied first.
2. Paste `migrations/0009_emergency_places.sql`, **Run**. Then `migrations/0010_fuel_media.sql`.
3. Paste `tests/0009_emergency_places.test.sql`, run it, expect `ALL PASSED`. Then `tests/0010_fuel_media.test.sql`, same. They roll back and leave no data.
4. Paste `seed/places_seed.sql` and run it (about 112 KB, 1,037 OpenStreetMap places). It is safe to run again (`on conflict` updates). The app does not read this table; it reads `assets/data/pune_places.json`.
5. Storage: check that **`request-media`** is listed with the lock icon (private), limit 5 MB, and that **Storage, Policies** shows three policies for it (client insert, client update, parties select).
6. Check the emergency numbers against the state before the demo (`select * from emergency_numbers`, or the admin screen **Master data**). 108 is entered as Maharashtra's ambulance number and 1033 as the NHAI highway helpline; they are not verified (R-029).
7. The fuel rates are demo values (petrol 104.50, diesel 92.00, fee 50). An admin changes them on the **Master data** screen.

`0009_emergency_places.test.sql` (7 checks) and `0010_fuel_media.test.sql` (14 checks) were run on the local engine on 2026-12-16 (all passed; 8 of 10 and 15 of 15 mutations caught, the two survivors being equivalent). They have not been run on the hosted project.

## Applying the Phase 6 migrations and the demo accounts
**Steps 1 and 2 were done on 2026-12-21 (through the connector; see below). Steps 3 to 5 are still to do.** In order, in the SQL editor:
1. Paste `migrations/0012_crash.sql`, **Run**. Then `migrations/0013_demo.sql`.
2. Paste `tests/0012_crash.test.sql`, run it, expect `ALL PASSED`. Then `tests/0013_demo.test.sql`, same. They roll back and leave no data. (Run them on a project with no important data in the demo tables: `0013_demo.test.sql` calls `demo_reset`, inside its rolled-back transaction.)
3. Open the app, set `DEMO_PASSWORD` in `env/dev.json` first, long-press the logo, Demo accounts, **Sign in** for each of the four accounts (the first sign-in creates it).
4. Paste and run `seed/demo_accounts.sql` once. It verifies the phones, sets the roles, registers the accounts in `demo_registry` and gives Demo Client two vehicles and a contact and Demo Mechanic an approved workshop in Baner. It is safe to run twice.
5. Sign in as Demo Admin or Demo Presenter and tap **Set up demo mechanics** in the Director once.

`0012_crash.test.sql` (7 sections) and `0013_demo.test.sql` (13 checks, including each of the five scenes run twice with a reset between) were run on the local engine on 2026-12-17: all passed; mutation checks caught 16 of 17 and 19 of 19 (the one survivor in 0012 is equivalent: the column type rounds the threshold anyway). On the hosted project (2026-12-21): `0012_crash.test.sql` ran to the end with no failure. `0013_demo.test.sql` was **not** run as written: it asserts exactly 2 bots and a named best match, and the hosted project has 14 seeded bots, so it can only pass on the local engine or an empty project. A smaller smoke test was run instead (seed, two complete jobs with a reset between, reset restored the baseline in 0.007 s and 0.002 s, a client refused `demo_reset` and `demo_seed`).

## Storage buckets (Phase 2)
Migration 0004 creates both buckets and their policies. Check them in the dashboard, **Storage**:
1. **`mechanic-docs`**: must be listed with the lock icon (private). Open **Configuration** and check: file size limit 5 MB, allowed types `image/jpeg`, `image/png`, `image/webp`.
2. **`avatars`**: must be listed as **public**, limit 2 MB, same image types.
3. **Storage, Policies**: under `objects` you should see policies for both buckets. For `mechanic-docs`: a mechanic can read, upload and replace only files in the folder named with their own user id, and an admin can read every file. For `avatars`: anyone can view, a user can write only in their own folder.
4. If a bucket is missing (it can happen if the migration was pasted in pieces): **New bucket**, name exactly `mechanic-docs` (turn **Public bucket** off) or `avatars` (turn it on), set the limit and types above, then re-run the `storage.objects` policy statements at the end of `0004_mechanics_admin.sql`.
5. Never make `mechanic-docs` public: it holds ID photos. The app reads them through short-lived signed links, and only for an admin.

## SQL tests
Files in `tests/` run inside one transaction and roll back. Paste one into the dashboard SQL editor (or run it with the CLI) and expect a final row reading `ALL PASSED`. `0002_profiles_sms_rls.test.sql` covers the sign-up trigger, profile and SMS privacy between users, blocked role escalation, `set_active_role`, admin reads, anon access and `ping()`. Last run: 2026-12-15, ALL PASSED.

`0003_vehicles.test.sql` (7 checks) covers the one-default rule, plate normalisation and duplicates, default promotion after a delete, and privacy between owners. `0004_mechanics_admin.test.sql` (11 checks) covers: a mechanic cannot change their own `verification`, other users and anon cannot read `mechanic-docs` files or rows, an admin can, approval needs the required documents, reject and suspend need a reason, every admin action lands in `admin_actions`. Phase 2 files were run on a local PostgreSQL-compatible engine (PGlite) with stand-in `auth` and `storage` schemas; they have not yet been run on the hosted project (do step 4 above and record the result).

`0005_nearby.test.sql` (9 checks) covers the golden distances, who is listed (approved, online, located, inside the radius), the ranking score, the problem map, that a mechanic is never offered to themselves, that clients read no mechanic rows directly, and the input checks. `0006_requests.test.sql` (15 checks) covers the request engine: the approximate card, a candidate unable to read the request or the exact pin, one winner among simultaneous accepts, the unlock through `request_counterpart`, the client-only start code, legal status steps, one open request per client, decline, escalation (5 km, 10 km, then the tow and helpline offer), cancel, the demo bot and Realtime membership. A single editor session cannot race itself, so true parallelism is checked by `tools/sql_local/accept_race.mjs`. Phase 3 files were run locally and on the hosted project on 2026-12-16 (all passed).

## Security advisor
Two intentional WARN lines after migration 0002: `is_admin()` and `set_active_role()` are SECURITY DEFINER and executable by signed-in users (decision D-009).
