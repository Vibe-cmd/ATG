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
| `0005_nearby.sql` | 3 | `haversine_km`, `nearby_mechanics` |
| `0006_requests.sql` | 3 | `service_requests`, `request_candidates`, request RPCs |
| `0007_messages_job.sql` | 4 | `messages`, `verify_start_otp` |
| `0008_billing.sql` | 4 | `quotes`, `payments`, `reviews` |
| `0009_emergency_places.sql` | 5 | `emergency_events`, `emergency_numbers`, `places_cache` |
| `0010_fuel_media.sql` | 5 | `fuel_prices`, `request-media` bucket |
| `0011_crash.sql` | 6 | `crash_settings`, `crash_events` |
| `0012_demo.sql` | 6 | demo seed, reset and bot functions |
| `0013_admin_stats.sql` | 6 (optional) | `admin_stats` |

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

## Security advisor
Two intentional WARN lines after migration 0002: `is_admin()` and `set_active_role()` are SECURITY DEFINER and executable by signed-in users (decision D-009).
