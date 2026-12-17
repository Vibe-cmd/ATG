-- ---------------------------------------------------------------------------
-- 0012_crash.test.sql  (Phase 6)
-- Written before the migration. Proves the crash side:
--   * crash_settings and crash_events are private to their owner (and an admin
--     can read them); nobody writes them directly, only through
--     save_crash_settings and log_crash_event;
--   * settings persist: saving twice keeps one row with the latest values;
--   * every number has a range the server enforces, and a bad save changes
--     nothing;
--   * a crash event records the outcome (cancelled, sos_sent or test) and may
--     point only at the caller's own request;
--   * a crash that starts an SOS can be logged as an emergency event with the
--     source crash_detect.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0012 applied.
--   A = a client, B = another client, AD = an admin.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'cr-a@example.invalid',  '{"full_name":"Aarav Kulkarni"}'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'cr-b@example.invalid',  '{"full_name":"Bela Client"}'),
  ('99999999-0000-0000-0000-000000000009', 'cr-ad@example.invalid', '{"full_name":"Admin Anya"}');

update public.profiles set roles = array['client','admin']::public.role_t[]
 where id = '99999999-0000-0000-0000-000000000009';

create function pg_temp.act(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true)
$$;

-- The numbers the "medium" preset uses, as the app saves them.
create function pg_temp.save_medium(p_enabled boolean default true) returns void language sql as $$
  select public.save_crash_settings(p_enabled, 'medium', 4.0, 6, 20, true, 15, true, true)
$$;

-- 1. Both tables exist with row level security, and clients cannot write them -----------
do $$
declare t text;
begin
  foreach t in array array['crash_settings', 'crash_events'] loop
    if not (select relrowsecurity from pg_class where oid = ('public.' || t)::regclass) then
      raise exception 'FAIL: row level security is off on %', t;
    end if;
  end loop;

  set local role anon;
  begin perform count(*) from public.crash_settings;
    raise exception 'FAIL: anon read crash_settings';
  exception when sqlstate '42501' then null; end;
  begin perform count(*) from public.crash_events;
    raise exception 'FAIL: anon read crash_events';
  exception when sqlstate '42501' then null; end;
  reset role;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin insert into public.crash_settings (user_id, enabled) values ('aaaaaaaa-0000-0000-0000-00000000000a', true);
    raise exception 'FAIL: a client inserted crash_settings directly';
  exception when sqlstate '42501' then null; end;
  begin update public.crash_settings set enabled = true;
    raise exception 'FAIL: a client updated crash_settings directly';
  exception when sqlstate '42501' then null; end;
  begin delete from public.crash_settings;
    raise exception 'FAIL: a client deleted crash_settings directly';
  exception when sqlstate '42501' then null; end;
  begin insert into public.crash_events (user_id, peak_g, stillness_ok, outcome)
    values ('aaaaaaaa-0000-0000-0000-00000000000a', 5, true, 'sos_sent');
    raise exception 'FAIL: a client inserted crash_events directly';
  exception when sqlstate '42501' then null; end;
  begin delete from public.crash_events;
    raise exception 'FAIL: a client deleted crash_events directly';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: row level security is on, anon reads nothing, and no client writes either table directly';
end $$;

-- 2. Settings persist: the second save updates the same row -----------------------------
do $$
declare n int; s public.crash_settings;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.save_crash_settings(false, 'medium', 4.0, 6, 20, true, 15, true, true);
  perform public.save_crash_settings(true, 'custom', 3.46, 4, 12, false, 0, false, false);
  select count(*) into n from public.crash_settings;
  select * into s from public.crash_settings;
  reset role;

  if n <> 1 then raise exception 'FAIL: saving twice should leave one row, found %', n; end if;
  if s.user_id <> 'aaaaaaaa-0000-0000-0000-00000000000a' or s.enabled is not true or s.preset <> 'custom'
     or s.threshold_g <> 3.5 or s.stillness_seconds <> 4 or s.countdown_seconds <> 12
     or s.require_driving is not false or s.min_speed_kmh <> 0
     or s.alert_contact is not false or s.auto_open_sos is not false then
    raise exception 'FAIL: the latest values should be saved, got %', row_to_json(s);
  end if;
  if s.updated_at is null then raise exception 'FAIL: updated_at should be set'; end if;
  raise notice 'PASS: saving twice keeps one row with the latest values (3.46 g is stored as 3.5)';
end $$;

-- 3. The server enforces every range, and a bad save changes nothing ---------------------
do $$
declare s public.crash_settings;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.save_crash_settings(true, 'custom', 1.4, 4, 12, false, 0, false, false);
    raise exception 'FAIL: a threshold under 1.5 g was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.save_crash_settings(true, 'custom', 10.1, 4, 12, false, 0, false, false);
    raise exception 'FAIL: a threshold over 10 g was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.save_crash_settings(true, 'custom', 4, 0, 12, false, 0, false, false);
    raise exception 'FAIL: a stillness of 0 seconds was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.save_crash_settings(true, 'custom', 4, 16, 12, false, 0, false, false);
    raise exception 'FAIL: a stillness over 15 seconds was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.save_crash_settings(true, 'custom', 4, 4, 4, false, 0, false, false);
    raise exception 'FAIL: a countdown under 5 seconds was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.save_crash_settings(true, 'custom', 4, 4, 61, false, 0, false, false);
    raise exception 'FAIL: a countdown over 60 seconds was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.save_crash_settings(true, 'custom', 4, 4, 12, true, -1, false, false);
    raise exception 'FAIL: a negative minimum speed was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.save_crash_settings(true, 'custom', 4, 4, 12, true, 121, false, false);
    raise exception 'FAIL: a minimum speed over 120 was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.save_crash_settings(null, 'custom', 4, 4, 12, true, 20, false, false);
    raise exception 'FAIL: a missing enabled flag was accepted';
  exception when sqlstate '22023' then null; end;
  -- The edges themselves are fine.
  perform public.save_crash_settings(true, 'custom', 1.5, 1, 5, true, 0, true, true);
  perform public.save_crash_settings(true, 'custom', 10, 15, 60, true, 120, true, true);
  perform public.save_crash_settings(true, 'custom', 3.5, 4, 12, false, 0, false, false);
  reset role;

  select * into s from public.crash_settings where user_id = 'aaaaaaaa-0000-0000-0000-00000000000a';
  if s.threshold_g <> 3.5 or s.stillness_seconds <> 4 or s.countdown_seconds <> 12 then
    raise exception 'FAIL: a refused save must not change the row, got %', row_to_json(s);
  end if;

  -- The table itself also refuses an out-of-range row (belt and braces).
  begin insert into public.crash_settings (user_id, threshold_g) values ('bbbbbbbb-0000-0000-0000-00000000000b', 99);
    raise exception 'FAIL: the table accepted a 99 g threshold';
  exception when check_violation then null; end;
  raise notice 'PASS: ranges 1.5 to 10 g, 1 to 15 s, 5 to 60 s and 0 to 120 km/h are enforced, and a refused save changes nothing';
end $$;

-- 4. Privacy: settings and events are read by their owner and an admin ----------------------
do $$
declare n int;
begin
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  perform pg_temp.save_medium(false);
  perform public.log_crash_event(5.5, true, 'cancelled');
  reset role;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select count(*) into n from public.crash_settings;
  if n <> 1 then raise exception 'FAIL: A should see only their own settings, saw %', n; end if;
  select count(*) into n from public.crash_events;
  if n <> 0 then raise exception 'FAIL: A saw B''s crash events'; end if;
  reset role;

  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  select count(*) into n from public.crash_events;
  if n <> 1 then raise exception 'FAIL: B should see their own event, saw %', n; end if;
  reset role;

  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  select count(*) into n from public.crash_settings;
  if n <> 2 then raise exception 'FAIL: the admin should read both settings rows, saw %', n; end if;
  select count(*) into n from public.crash_events;
  if n <> 1 then raise exception 'FAIL: the admin should read the crash event, saw %', n; end if;
  reset role;
  raise notice 'PASS: users read only their own crash rows; an admin reads all';
end $$;

-- 5. log_crash_event: the three outcomes, and only the caller's own request ------------------
do $$
declare ra uuid; rb uuid; e public.crash_events; n int;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  ra := public.create_request(p_kind => 'sos', p_problem => 'accident', p_lat => 18.5590, p_lng => 73.7868);
  reset role;
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  rb := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  reset role;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.log_crash_event(6.2, true, 'sos_sent', ra);
  perform public.log_crash_event(4.1, true, 'cancelled');
  perform public.log_crash_event(2.5, false, 'test', null);
  select count(*) into n from public.crash_events;
  select * into e from public.crash_events where outcome = 'sos_sent';
  reset role;

  if n <> 3 then raise exception 'FAIL: A should have 3 events, found %', n; end if;
  if e.user_id <> 'aaaaaaaa-0000-0000-0000-00000000000a' or e.peak_g <> 6.2 or e.stillness_ok is not true
     or e.request_id <> ra then
    raise exception 'FAIL: the sos_sent event is wrong: %', row_to_json(e);
  end if;
  if exists (select 1 from public.crash_events where outcome = 'test' and (stillness_ok is not false or request_id is not null)) then
    raise exception 'FAIL: the test event should keep stillness_ok false and no request';
  end if;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.log_crash_event(6.2, true, 'sos_sent', rb);
    raise exception 'FAIL: A pointed a crash event at B''s request';
  exception when sqlstate '42501' then null; end;
  begin perform public.log_crash_event(6.2, true, 'sos_sent', gen_random_uuid());
    raise exception 'FAIL: a crash event pointed at a request that does not exist';
  exception when sqlstate '42501' then null; end;
  begin perform public.log_crash_event(0, true, 'cancelled');
    raise exception 'FAIL: a peak of 0 g was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.log_crash_event(60, true, 'cancelled');
    raise exception 'FAIL: a peak over 50 g was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.log_crash_event(5, null, 'cancelled');
    raise exception 'FAIL: a missing stillness flag was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.log_crash_event(5, true, null);
    raise exception 'FAIL: a missing outcome was accepted';
  exception when sqlstate '22023' then null; end;
  reset role;

  set local role anon;
  begin perform public.log_crash_event(5, true, 'cancelled');
    raise exception 'FAIL: anon logged a crash event';
  exception when sqlstate '42501' then null; end;
  begin perform public.save_crash_settings(true, 'medium', 4.0, 6, 20, true, 15, true, true);
    raise exception 'FAIL: anon saved crash settings';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- Signed in as the authenticated role but with no user behind the token: the
  -- function's own guard refuses (a second wall behind the grant).
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  set local role authenticated;
  begin perform public.log_crash_event(5, true, 'cancelled');
    raise exception 'FAIL: a token with no user logged a crash event';
  exception when sqlstate '28000' then null; end;
  begin perform public.save_crash_settings(true, 'medium', 4.0, 6, 20, true, 15, true, true);
    raise exception 'FAIL: a token with no user saved crash settings';
  exception when sqlstate '28000' then null; end;
  reset role;
  raise notice 'PASS: events record cancelled, sos_sent and test; only your own request can be linked; anon and a token with no user are refused';
end $$;

-- 6. A crash that starts an SOS is also an emergency event from crash_detect -------------------
do $$
declare eid uuid; e public.emergency_events;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  eid := public.log_emergency_event('crash', 18.5590, 73.7868, 'crash_detect');
  select * into e from public.emergency_events where id = eid;
  reset role;
  if e.kind <> 'crash' or e.source <> 'crash_detect' or e.user_id <> 'aaaaaaaa-0000-0000-0000-00000000000a' then
    raise exception 'FAIL: the emergency event should be kind crash, source crash_detect: %', row_to_json(e);
  end if;
  raise notice 'PASS: log_emergency_event records a crash with the source crash_detect';
end $$;

-- 7. Deleting a request keeps the crash event (the link is cleared) -----------------------------
do $$
declare ra uuid; n int;
begin
  select request_id into ra from public.crash_events where outcome = 'sos_sent';
  if ra is null then raise exception 'FAIL: the earlier sos_sent event should point at a request'; end if;
  delete from public.service_requests where id = ra;
  select count(*) into n from public.crash_events where outcome = 'sos_sent' and request_id is null;
  if n <> 1 then raise exception 'FAIL: deleting the request should keep the event and clear the link'; end if;
  raise notice 'PASS: a crash event outlives its request';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
