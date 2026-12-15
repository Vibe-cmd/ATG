-- 0005_nearby.test.sql  (Phase 3)
-- Written before the migration. Proves haversine_km and nearby_mechanics:
-- only approved, online mechanics inside the radius are returned, ranked by the
-- score in DESIGN.md section 6, and nothing private about a mechanic leaks.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0005 applied.
--   Client origin is Baner (18.5590, 73.7868). Golden numbers were computed
--   independently in JavaScript and are the same ones the Dart test uses.
--   C = client, X = a person who is both client and mechanic.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('c0000000-0000-0000-0000-000000000001', 'near-c@example.invalid', '{"full_name":"Client C"}'),
  ('c0000000-0000-0000-0000-0000000000f1', 'near-x@example.invalid', '{"full_name":"Both X"}');

-- Mechanics are simulated people (no login), exactly as the seed creates them.
insert into public.profiles (id, full_name, phone, email) values
  ('a1000000-0000-0000-0000-000000000001', 'Near Nina',    '+91 90000 00001', 'secret-1@example.invalid'),
  ('a1000000-0000-0000-0000-000000000002', 'Mid Manoj',    '+91 90000 00002', null),
  ('a1000000-0000-0000-0000-000000000003', 'Far Farid',    '+91 90000 00003', null),
  ('a1000000-0000-0000-0000-000000000004', 'Wide Wasim',   '+91 90000 00004', null),
  ('a1000000-0000-0000-0000-000000000005', 'Offline Omar', '+91 90000 00005', null),
  ('a1000000-0000-0000-0000-000000000006', 'Pending Pia',  '+91 90000 00006', null),
  ('a1000000-0000-0000-0000-000000000007', 'Suspended Sam','+91 90000 00007', null),
  ('a1000000-0000-0000-0000-000000000008', 'Nowhere Neha', '+91 90000 00008', null);

insert into public.mechanic_profiles
  (user_id, workshop_name, area, specialities, service_radius_km, verification,
   reject_reason, is_online, lat, lng, rating_avg, jobs_count, offers_fuel_delivery, is_simulated)
values
  ('a1000000-0000-0000-0000-000000000001', 'Nina Garage',   'Baner',  array['flat_tyre','dead_battery'], 5, 'approved', null,        true,  18.5680, 73.7868, 4.9, 40, false, true),
  ('a1000000-0000-0000-0000-000000000002', 'Manoj Motors',  'Aundh',  array['engine_trouble','towing'],  5, 'approved', null,        true,  18.5590, 73.8100, 4.7, 12, true,  true),
  ('a1000000-0000-0000-0000-000000000003', 'Farid Fix',    'Kothrud',array['flat_tyre'],                5, 'approved', null,        true,  18.5300, 73.7868, 0,   0,  false, true),
  ('a1000000-0000-0000-0000-000000000004', 'Wasim Works',  'Shivajinagar', array['lockout'],            5, 'approved', null,        true,  18.5590, 73.8500, 4.2, 8,  false, true),
  ('a1000000-0000-0000-0000-000000000005', 'Omar Offline',  'Baner',  array['flat_tyre'],                5, 'approved', null,        false, 18.5600, 73.7870, 4.5, 3,  false, true),
  ('a1000000-0000-0000-0000-000000000006', 'Pia Pending',   'Baner',  array['flat_tyre'],                5, 'pending',  null,        false, 18.5600, 73.7870, 0,   0,  false, true),
  ('a1000000-0000-0000-0000-000000000007', 'Sam Suspended', 'Baner',  array['flat_tyre'],                5, 'suspended','fraud',     false, 18.5600, 73.7870, 4.0, 2,  false, true),
  ('a1000000-0000-0000-0000-000000000008', 'Neha Nowhere',  null,     array['flat_tyre'],                5, 'approved', null,        true,  null,    null,    4.0, 2,  false, true);

-- "Both X" is also an approved online mechanic right next to the client.
insert into public.mechanic_profiles
  (user_id, workshop_name, area, specialities, verification, is_online, lat, lng, rating_avg, jobs_count)
values
  ('c0000000-0000-0000-0000-0000000000f1', 'X Garage', 'Baner', array['flat_tyre'], 'approved', true, 18.5591, 73.7869, 5, 99);

-- 1. haversine_km: golden values, zero distance, symmetry --------------------
do $$
declare d double precision;
begin
  d := public.haversine_km(18.5590, 73.7868, 18.5680, 73.7868);
  if abs(d - 1.000756) > 0.0001 then raise exception 'FAIL: Baner to M1 should be 1.000756 km, got %', d; end if;

  d := public.haversine_km(18.5590, 73.7868, 18.5308, 73.8474);
  if abs(d - 7.116593) > 0.0001 then raise exception 'FAIL: Baner to Shivajinagar should be 7.116593 km, got %', d; end if;

  if public.haversine_km(18.5, 73.8, 18.5, 73.8) <> 0 then raise exception 'FAIL: distance to self must be 0'; end if;

  if abs(public.haversine_km(18.5590, 73.7868, 18.4575, 73.8677)
       - public.haversine_km(18.4575, 73.8677, 18.5590, 73.7868)) > 1e-9 then
    raise exception 'FAIL: haversine_km must be symmetric';
  end if;
  raise notice 'PASS: haversine_km matches the golden distances and is symmetric';
end $$;

-- 2. Only approved, online, located mechanics inside the radius ---------------
do $$
declare names text[]; n int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  select array_agg(full_name order by score desc, distance_km)
    into names
    from public.nearby_mechanics(18.5590, 73.7868, 5, 'flat_tyre');
  reset role;

  -- Inside 5 km and eligible: Both X (0.01 km), Near Nina, Mid Manoj, Far Farid.
  if names is null or cardinality(names) <> 4 then
    raise exception 'FAIL: expected 4 mechanics within 5 km, got %', names;
  end if;
  if names <> array['Both X', 'Near Nina', 'Far Farid', 'Mid Manoj'] then
    raise exception 'FAIL: ranking order is wrong, got %', names;
  end if;
  raise notice 'PASS: only approved, online, located mechanics within the radius are listed, best score first';
end $$;

-- 3. The radius is a hard limit and widens on request -------------------------
do $$
declare n5 int; n10 int; n1 int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n1  from public.nearby_mechanics(18.5590, 73.7868, 1, null);
  select count(*) into n5  from public.nearby_mechanics(18.5590, 73.7868, 5, null);
  select count(*) into n10 from public.nearby_mechanics(18.5590, 73.7868, 10, null);
  reset role;
  -- 1 km: Both X only (Near Nina is 1.0008 km). 5 km: + Nina, Manoj, Farid. 10 km: + Wasim.
  if n1 <> 1 or n5 <> 4 or n10 <> 5 then
    raise exception 'FAIL: radius counts should be 1/4/5, got %/%/%', n1, n5, n10;
  end if;
  raise notice 'PASS: the radius is respected (1 km: 1, 5 km: 4, 10 km: 5)';
end $$;

-- 4. Score: golden values for the formula in DESIGN.md ------------------------
--    0.45 proximity + 0.25 rating + 0.20 speciality + 0.10 response speed.
--    An unrated mechanic (no jobs) counts as 0.7; no history counts as 0.5.
do $$
declare s1 numeric; s2 numeric; s3 numeric; p1 numeric; m2 boolean; m3 boolean; d1 numeric;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select score, distance_km, speciality_match into s1, d1, m2 from public.nearby_mechanics(18.5590, 73.7868, 5, 'flat_tyre') where full_name = 'Near Nina';
  select score, speciality_match into s2, m2 from public.nearby_mechanics(18.5590, 73.7868, 5, 'flat_tyre') where full_name = 'Mid Manoj';
  select score, speciality_match into s3, m3 from public.nearby_mechanics(18.5590, 73.7868, 5, 'flat_tyre') where full_name = 'Far Farid';
  reset role;

  if abs(s1 - 0.8549) > 0.0001 then raise exception 'FAIL: Near Nina score should be 0.8549, got %', s1; end if;
  if abs(s2 - 0.5149) > 0.0001 then raise exception 'FAIL: Mid Manoj score should be 0.5149, got %', s2; end if;
  if abs(s3 - 0.5848) > 0.0001 then raise exception 'FAIL: Far Farid (unrated) score should be 0.5848, got %', s3; end if;
  if abs(d1 - 1.0008) > 0.0001 then raise exception 'FAIL: distance_km should be rounded to 4 places, got %', d1; end if;
  raise notice 'PASS: scores match the golden values (0.8549, 0.5149, 0.5848)';
end $$;

-- 5. Speciality matching per problem ------------------------------------------
do $$
declare r record; got text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  -- dead_battery: only Near Nina lists it.
  select string_agg(full_name, ',' order by full_name) into got
    from public.nearby_mechanics(18.5590, 73.7868, 5, 'dead_battery') where speciality_match;
  if got <> 'Near Nina' then raise exception 'FAIL: dead_battery matches only Near Nina, got %', got; end if;

  -- wont_start is a battery or engine problem.
  select string_agg(full_name, ',' order by full_name) into got
    from public.nearby_mechanics(18.5590, 73.7868, 5, 'wont_start') where speciality_match;
  if got <> 'Mid Manoj,Near Nina' then raise exception 'FAIL: wont_start matches battery or engine, got %', got; end if;

  -- out_of_fuel is answered by fuel-delivery mechanics.
  select string_agg(full_name, ',' order by full_name) into got
    from public.nearby_mechanics(18.5590, 73.7868, 5, 'out_of_fuel') where speciality_match;
  if got <> 'Mid Manoj' then raise exception 'FAIL: out_of_fuel matches fuel-delivery mechanics, got %', got; end if;

  -- accident needs towing.
  select string_agg(full_name, ',' order by full_name) into got
    from public.nearby_mechanics(18.5590, 73.7868, 5, 'accident') where speciality_match;
  if got <> 'Mid Manoj' then raise exception 'FAIL: accident matches towing, got %', got; end if;

  -- other, or no problem given, matches everyone.
  if (select count(*) from public.nearby_mechanics(18.5590, 73.7868, 5, 'other') where not speciality_match) <> 0
     or (select count(*) from public.nearby_mechanics(18.5590, 73.7868, 5, null) where not speciality_match) <> 0 then
    raise exception 'FAIL: other / no problem must match everyone';
  end if;
  reset role;
  raise notice 'PASS: speciality matching follows the problem map';
end $$;

-- 6. The caller never appears in their own results ----------------------------
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c0000000-0000-0000-0000-0000000000f1', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.nearby_mechanics(18.5590, 73.7868, 5, null) where full_name = 'Both X';
  reset role;
  if n <> 0 then raise exception 'FAIL: a mechanic sees themselves in nearby results'; end if;
  raise notice 'PASS: a person who is also a mechanic is not offered to themselves';
end $$;

-- 7. Privacy: only public card fields, no table access ------------------------
do $$
declare cols text[]; n int; leaked text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  -- The client cannot read mechanic_profiles directly.
  select count(*) into n from public.mechanic_profiles;
  reset role;
  if n <> 0 then raise exception 'FAIL: a client reads % mechanic_profiles rows directly', n; end if;

  -- The output columns of nearby_mechanics are the card, nothing more.
  select array_agg(x) into cols from (
    select unnest(p.proargnames) as x, unnest(p.proargmodes) as m
      from pg_proc p join pg_namespace s on s.oid = p.pronamespace
     where s.nspname = 'public' and p.proname = 'nearby_mechanics'
  ) t where m = 't';
  foreach leaked in array array['email', 'verification', 'reject_reason', 'verified_at', 'file_path', 'service_radius_km', 'address'] loop
    if leaked = any (cols) then raise exception 'FAIL: nearby_mechanics exposes %', leaked; end if;
  end loop;
  if not (cols @> array['user_id', 'full_name', 'workshop_name', 'phone', 'lat', 'lng', 'distance_km', 'score', 'rating_avg']) then
    raise exception 'FAIL: nearby_mechanics is missing a card column, has %', cols;
  end if;
  raise notice 'PASS: clients read no mechanic rows directly and nearby_mechanics exposes only card fields';
end $$;

-- 8. Signed-out callers and internal helpers ----------------------------------
do $$
begin
  set local role anon;
  begin
    perform * from public.nearby_mechanics(18.5590, 73.7868, 5, null);
    raise exception 'FAIL: anon can call nearby_mechanics';
  exception when insufficient_privilege then null; end;
  reset role;

  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin
    perform * from public._eligible_mechanics(18.5590, 73.7868, 5, null, null);
    raise exception 'FAIL: a client can call the internal ranking helper';
  exception when insufficient_privilege then null; end;
  reset role;
  raise notice 'PASS: signed-out callers and clients cannot reach nearby_mechanics or its helper';
end $$;

-- 9. Bad input is refused ------------------------------------------------------
do $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'c0000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin
    perform * from public.nearby_mechanics(95, 73.7868, 5, null);
    raise exception 'FAIL: latitude 95 accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform * from public.nearby_mechanics(18.5, 73.7, 0, null);
    raise exception 'FAIL: radius 0 accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform * from public.nearby_mechanics(18.5, 73.7, 100, null);
    raise exception 'FAIL: radius 100 accepted';
  exception when invalid_parameter_value then null; end;
  reset role;
  raise notice 'PASS: out-of-range coordinates and radius are refused';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
