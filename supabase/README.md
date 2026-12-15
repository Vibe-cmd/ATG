# Supabase notes

Hosted free project, no custom server. Filled in as phases add steps.

## Migrations
Numbered SQL files in `migrations/`. Apply in order, either with the Supabase CLI (`supabase db push`, after `supabase link`) or by pasting each file into the dashboard SQL editor. Never edit a file after it has been applied. Add a new number instead.

| File | Phase | Contents |
|---|---|---|
| `0001_core_enums.sql` | 1 | Enums, `ping()` (applied 2026-12-15) |
| `0002_profiles_auth.sql` | 1 | `profiles`, sign-up trigger, `sms_outbox`, `set_active_role()`, column grants (applied 2026-12-15) |
| `0003_vehicles.sql` | 2 | `vehicles` |
| `0004_mechanics_admin.sql` | 2 | `mechanic_profiles`, `mechanic_documents`, `admin_actions`, buckets |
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
- Storage: buckets are created by migrations (Phases 2 and 5).
- Before the demo: open the project dashboard the day before, because free projects can pause when idle.

## Making an account admin (Phase 2)
Run in the SQL editor, replacing the email:
```sql
update profiles set roles = array['client','admin']::role_t[] where email = 'you@example.com';
```
Never ship the service-role key in the app.

## SQL tests
Files in `tests/` run inside one transaction and roll back. Paste one into the dashboard SQL editor (or run it with the CLI) and expect a final row reading `ALL PASSED`. `0002_profiles_sms_rls.test.sql` covers the sign-up trigger, profile and SMS privacy between users, blocked role escalation, `set_active_role`, admin reads, anon access and `ping()`. Last run: 2026-12-15, ALL PASSED.

## Security advisor
Two intentional WARN lines after migration 0002: `is_admin()` and `set_active_role()` are SECURITY DEFINER and executable by signed-in users (decision D-009).
