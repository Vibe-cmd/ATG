# Local SQL checks (not part of the app)

Two small Node scripts that run the migrations and the SQL tests on a local PostgreSQL, so a change to `supabase/` can be checked before it goes to the hosted project. Nothing here is a dependency of the Flutter app and nothing here is shipped.

| Script | Engine | Use |
|---|---|---|
| `run.mjs` | PGlite (PostgreSQL in the Node process) | Applies migrations up to a number, optionally a seed, then each SQL test. Fast. One session, so it cannot race |
| `accept_race.mjs` | A real PostgreSQL 17 server (embedded-postgres) with several connections | Proves the request engine under true parallelism: one winner among six simultaneous accepts, accept racing cancel, one job per mechanic |
| `bootstrap.sql` | | Stand-ins for the Supabase pieces a plain PostgreSQL lacks: the `anon`, `authenticated` and `service_role` roles, `auth.uid()`, `auth.users`, the storage tables and the `supabase_realtime` publication |

## One-off install
Pick any folder outside the repo, for example `C:\tmp\atg-sql-tools`:
```bash
mkdir atg-sql-tools && cd atg-sql-tools
npm init -y
npm install @electric-sql/pglite embedded-postgres pg
```
Then tell the scripts where it is (a folder that contains `node_modules`):
```bash
export ATG_SQL_TOOLS=/c/tmp/atg-sql-tools
```

## Run
From the repo root:
```bash
# Migrations 0001 to 0006, then the two Phase 3 tests
node tools/sql_local/run.mjs . 6 supabase/tests/0005_nearby.test.sql supabase/tests/0006_requests.test.sql

# Migrations 0001 to 0008, then the two Phase 4 tests
node tools/sql_local/run.mjs . 8 supabase/tests/0007_messages_job.test.sql supabase/tests/0008_billing.test.sql

# Migrations 0001 to 0010, then the two Phase 5 tests
node tools/sql_local/run.mjs . 10 supabase/tests/0009_emergency_places.test.sql supabase/tests/0010_fuel_media.test.sql

# Migrations 0001 to 0013, then the Phase 6 tests (crash needs 12, demo needs 13)
node tools/sql_local/run.mjs . 13 supabase/tests/0012_crash.test.sql supabase/tests/0013_demo.test.sql

# Add the seed, then your own checks
node tools/sql_local/run.mjs . 6 --seed supabase/seed/pune_seed.sql

# Parallel accept test, 30 rounds (starts and stops its own server on a random port)
node tools/sql_local/accept_race.mjs . 30
```
Expect `ALL PASSED` for every test file. A failure prints `FAIL: ...` with the reason.

## Caveats
- These engines use stand-in `auth` and `storage` schemas. A pass here is strong evidence, not proof about the hosted project: run the same files in the Supabase SQL editor too and record the result.
- `accept_race.mjs` downloads a PostgreSQL binary on first install. It stops only the server it started.
