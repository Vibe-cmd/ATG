-- ---------------------------------------------------------------------------
-- 0009_emergency_places.test.sql  (Phase 5)
-- Written before the migration. Proves the emergency side: the master list of
-- numbers (read by every signed-in user, changed only by an admin through an
-- audited function), emergency events (logged only through log_emergency_event,
-- read only by their owner and an admin) and the places cache (read by every
-- signed-in user, never written from the app).
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0009 applied.
--   A = a client, B = another client, AD = an admin.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'em-a@example.invalid',  '{"full_name":"Aarav Kulkarni"}'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'em-b@example.invalid',  '{"full_name":"Bela Client"}'),
  ('99999999-0000-0000-0000-000000000009', 'em-ad@example.invalid', '{"full_name":"Admin Anya"}');

update public.profiles set roles = array['client','admin']::public.role_t[]
 where id = '99999999-0000-0000-0000-000000000009';

create function pg_temp.act(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true)
$$;

-- 1. The master list --------------------------------------------------------------
do $$
declare n int; r record;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select count(*) into n from public.emergency_numbers;
  reset role;
  if n <> 5 then raise exception 'FAIL: expected 5 emergency numbers, found %', n; end if;

  for r in
    select * from (values
      ('general', '112'), ('ambulance', '108'), ('police', '100'),
      ('fire', '101'), ('highway_helpline', '1033')) v(kind, num)
  loop
    if not exists (select 1 from public.emergency_numbers e where e.kind = r.kind and e.number = r.num) then
      raise exception 'FAIL: % should be % in the master list', r.kind, r.num;
    end if;
  end loop;

  -- Each row has a label, a region and a sort position for the screen.
  if exists (select 1 from public.emergency_numbers where btrim(label) = '' or region is null) then
    raise exception 'FAIL: every number needs a label and a region';
  end if;
  raise notice 'PASS: the master list has 112, 108, 100, 101 and 1033, readable when signed in';
end $$;

-- 2. Who can read and who can write the master list ------------------------------------
do $$
declare n int;
begin
  set local role anon;
  begin perform count(*) from public.emergency_numbers;
    raise exception 'FAIL: anon read the emergency numbers';
  exception when sqlstate '42501' then null; end;
  reset role;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin update public.emergency_numbers set number = '999';
    raise exception 'FAIL: a client rewrote an emergency number directly';
  exception when sqlstate '42501' then null; end;
  begin insert into public.emergency_numbers (kind, label, number, region) values ('police', 'x', '911', 'x');
    raise exception 'FAIL: a client inserted an emergency number directly';
  exception when sqlstate '42501' then null; end;
  begin delete from public.emergency_numbers;
    raise exception 'FAIL: a client deleted emergency numbers directly';
  exception when sqlstate '42501' then null; end;
  begin perform public.admin_set_emergency_number('police', 'Police', '911');
    raise exception 'FAIL: a client used the admin function';
  exception when sqlstate '42501' then null; end;
  reset role;

  select count(*) into n from public.emergency_numbers where number = '999' or number = '911';
  if n <> 0 then raise exception 'FAIL: a number changed without an admin'; end if;
  raise notice 'PASS: anon cannot read, and no client can change the master list';
end $$;

-- 3. The admin changes a number, and it is logged ------------------------------------------
do $$
declare before_n int; after_n int; a record;
begin
  select count(*) into before_n from public.admin_actions;
  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  perform public.admin_set_emergency_number('highway_helpline', 'Highway helpline (NHAI)', ' 1033 ');
  reset role;

  if not exists (select 1 from public.emergency_numbers where kind = 'highway_helpline'
                    and label = 'Highway helpline (NHAI)' and number = '1033') then
    raise exception 'FAIL: the label and the trimmed number should be saved';
  end if;
  select count(*) into after_n from public.admin_actions;
  if after_n <> before_n + 1 then raise exception 'FAIL: the change should write one audit row'; end if;
  select * into a from public.admin_actions order by created_at desc, id limit 1;
  if a.action <> 'emergency_number_set' or a.target_type <> 'emergency_number'
     or a.admin_id <> '99999999-0000-0000-0000-000000000009' then
    raise exception 'FAIL: the audit row is wrong: %', row_to_json(a);
  end if;

  -- Bad input is refused and nothing changes.
  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  begin perform public.admin_set_emergency_number('police', 'Police', 'call me');
    raise exception 'FAIL: a number with letters was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.admin_set_emergency_number('police', 'Police', '12');
    raise exception 'FAIL: a two digit number was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.admin_set_emergency_number('police', '', '100');
    raise exception 'FAIL: an empty label was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.admin_set_emergency_number('towing', 'Tow', '123');
    raise exception 'FAIL: an unknown kind was accepted';
  exception when sqlstate 'P0002' then null; end;
  reset role;
  if (select number from public.emergency_numbers where kind = 'police') <> '100' then
    raise exception 'FAIL: police should still be 100';
  end if;
  raise notice 'PASS: an admin edits a number through the audited function and bad input is refused';
end $$;

-- 4. log_emergency_event ------------------------------------------------------------------
do $$
declare eid uuid; e public.emergency_events; n int;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  eid := public.log_emergency_event('ambulance', 18.5590, 73.7868);
  reset role;
  select * into e from public.emergency_events where id = eid;
  if e.user_id <> 'aaaaaaaa-0000-0000-0000-00000000000a' or e.kind <> 'ambulance'
     or e.source <> 'manual' or e.lat <> 18.5590 or e.lng <> 73.7868 or e.created_at is null then
    raise exception 'FAIL: the event is wrong: %', row_to_json(e);
  end if;

  -- The new "general" kind exists for 112, and the position may be unknown.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.log_emergency_event('general', null, null);
  reset role;
  select count(*) into n from public.emergency_events where kind = 'general' and lat is null;
  if n <> 1 then raise exception 'FAIL: 112 should log with no position'; end if;

  -- A position that is not on the map is refused; so is half a position.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.log_emergency_event('police', 95, 73);
    raise exception 'FAIL: a latitude of 95 was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.log_emergency_event('police', 18.5, null);
    raise exception 'FAIL: a latitude with no longitude was accepted';
  exception when sqlstate '22023' then null; end;
  reset role;

  set local role anon;
  begin perform public.log_emergency_event('police', 18.5, 73.8);
    raise exception 'FAIL: anon logged an event';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: an event is logged for the caller only, with or without a position';
end $$;

-- 5. Who reads events -------------------------------------------------------------------------
do $$
declare n int;
begin
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  perform public.log_emergency_event('fire', 18.56, 73.78);
  select count(*) into n from public.emergency_events;
  reset role;
  if n <> 1 then raise exception 'FAIL: B should see only their own event, saw %', n; end if;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select count(*) into n from public.emergency_events;
  reset role;
  if n <> 2 then raise exception 'FAIL: A should see their two events, saw %', n; end if;

  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  select count(*) into n from public.emergency_events;
  reset role;
  if n <> 3 then raise exception 'FAIL: the admin should see all three events, saw %', n; end if;

  -- Nobody writes events directly.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin insert into public.emergency_events (user_id, kind) values ('aaaaaaaa-0000-0000-0000-00000000000a', 'police');
    raise exception 'FAIL: a client inserted an event directly';
  exception when sqlstate '42501' then null; end;
  begin update public.emergency_events set kind = 'fire';
    raise exception 'FAIL: a client edited an event';
  exception when sqlstate '42501' then null; end;
  begin delete from public.emergency_events;
    raise exception 'FAIL: a client deleted events';
  exception when sqlstate '42501' then null; end;
  reset role;

  set local role anon;
  begin perform count(*) from public.emergency_events;
    raise exception 'FAIL: anon read emergency events';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: events are read by their owner and an admin only, and never written directly';
end $$;

-- 6. places_cache --------------------------------------------------------------------------------
do $$
declare n int;
begin
  insert into public.places_cache (osm_id, kind, name, brand, lat, lng, tags)
  values ('node/1', 'fuel', 'Test Pump', 'Demo Oil', 18.56, 73.79, '{"fuel:diesel":"yes"}'),
         ('node/2', 'hospital', 'Test Hospital', null, 18.55, 73.80, '{}'),
         ('node/3', 'charging', 'Test Charger', null, 18.57, 73.78, '{}');

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select count(*) into n from public.places_cache;
  if n <> 3 then raise exception 'FAIL: a signed-in user should read the cache, saw %', n; end if;
  begin insert into public.places_cache (osm_id, kind, name, lat, lng) values ('node/9', 'fuel', 'x', 1, 1);
    raise exception 'FAIL: a client wrote to the places cache';
  exception when sqlstate '42501' then null; end;
  begin update public.places_cache set name = 'x';
    raise exception 'FAIL: a client edited the places cache';
  exception when sqlstate '42501' then null; end;
  begin delete from public.places_cache;
    raise exception 'FAIL: a client emptied the places cache';
  exception when sqlstate '42501' then null; end;
  reset role;

  begin insert into public.places_cache (osm_id, kind, name, lat, lng) values ('node/8', 'bank', 'x', 1, 1);
    raise exception 'FAIL: an unknown place kind was accepted';
  exception when check_violation then null; end;
  begin insert into public.places_cache (osm_id, kind, name, lat, lng) values ('node/7', 'fuel', 'x', 99, 1);
    raise exception 'FAIL: a latitude of 99 was accepted';
  exception when check_violation then null; end;

  set local role anon;
  begin perform count(*) from public.places_cache;
    raise exception 'FAIL: anon read the places cache';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: signed-in users read the places cache, nobody writes it from the app';
end $$;

-- 7. Realtime is not needed here; the tables must have row level security ------------------
do $$
declare t text;
begin
  foreach t in array array['emergency_numbers', 'emergency_events', 'places_cache'] loop
    if not (select relrowsecurity from pg_class where oid = ('public.' || t)::regclass) then
      raise exception 'FAIL: row level security is off on %', t;
    end if;
  end loop;
  raise notice 'PASS: row level security is on for all three tables';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
