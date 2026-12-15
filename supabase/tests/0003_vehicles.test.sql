-- 0003_vehicles.test.sql  (Phase 2)
-- Proves the garage rules: one default per owner, privacy between users, and
-- that the default flag and owner cannot be edited directly.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0003 applied.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'veh-a@example.invalid', '{"full_name":"Veh A"}'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'veh-b@example.invalid', '{"full_name":"Veh B"}');

-- 1. First vehicle is the default; the second is not; reg numbers are tidied --
do $$
declare first_id uuid; second_id uuid; d1 boolean; d2 boolean; reg text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  insert into public.vehicles (owner_id, make, model, fuel, reg_number, insurance_expiry)
  values ('aaaaaaaa-0000-0000-0000-000000000001', 'Maruti', 'Swift', 'petrol', ' mh12  ab 4521 ', current_date + 30)
  returning id into first_id;

  insert into public.vehicles (owner_id, make, model, kind, fuel, reg_number)
  values ('aaaaaaaa-0000-0000-0000-000000000001', 'Honda', 'Activa', 'bike', 'petrol', 'MH14 CD 7788')
  returning id into second_id;

  select is_default, reg_number into d1, reg from public.vehicles where id = first_id;
  select is_default into d2 from public.vehicles where id = second_id;

  reset role;
  if not d1 then raise exception 'FAIL: the first vehicle must become the default'; end if;
  if d2 then raise exception 'FAIL: the second vehicle must not become the default'; end if;
  if reg <> 'MH12 AB 4521' then raise exception 'FAIL: reg number not normalised, got %', reg; end if;
  raise notice 'PASS: first vehicle is the default and reg numbers are normalised';
end $$;

-- 2. Users cannot see, edit or delete each other's vehicles ------------------
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'bbbbbbbb-0000-0000-0000-000000000002', 'role', 'authenticated')::text, true);
  set local role authenticated;

  select count(*) into n from public.vehicles;
  if n <> 0 then raise exception 'FAIL: user B sees % of A''s vehicles', n; end if;

  update public.vehicles set make = 'Hacked';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: user B updated A''s vehicle'; end if;

  delete from public.vehicles;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: user B deleted A''s vehicle'; end if;

  -- B cannot add a vehicle that belongs to A.
  begin
    insert into public.vehicles (owner_id, make, model, reg_number)
    values ('aaaaaaaa-0000-0000-0000-000000000001', 'Fake', 'Car', 'MH01 ZZ 0001');
    raise exception 'FAIL: user B inserted a vehicle for user A';
  exception when insufficient_privilege then
    null; -- expected: row level security violation
  end;

  reset role;
  raise notice 'PASS: users cannot read, edit, delete or add vehicles for each other';
end $$;

-- 3. The default flag and the owner cannot be edited directly ------------------
do $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    update public.vehicles set is_default = true where make = 'Honda';
    raise exception 'FAIL: user A set is_default directly';
  exception when insufficient_privilege then
    null; -- expected
  end;

  begin
    update public.vehicles set owner_id = 'bbbbbbbb-0000-0000-0000-000000000002';
    raise exception 'FAIL: user A handed a vehicle to user B';
  exception when insufficient_privilege then
    null; -- expected
  end;

  reset role;
  raise notice 'PASS: is_default and owner_id cannot be changed directly';
end $$;

-- 4. set_default_vehicle moves the flag and keeps exactly one default ---------
do $$
declare honda uuid; defaults int; is_honda_default boolean; b_vehicle uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  select id into honda from public.vehicles where make = 'Honda';
  perform public.set_default_vehicle(honda);

  select count(*) into defaults from public.vehicles where is_default;
  select is_default into is_honda_default from public.vehicles where id = honda;
  if defaults <> 1 or not is_honda_default then
    raise exception 'FAIL: expected exactly one default (the Honda), got % defaults', defaults;
  end if;

  -- A cannot make one of B's vehicles their default. (B has none yet, so make
  -- one as postgres, then try as A.)
  reset role;
  insert into public.vehicles (owner_id, make, model, reg_number)
  values ('bbbbbbbb-0000-0000-0000-000000000002', 'Tata', 'Nexon', 'MH12 EF 1111')
  returning id into b_vehicle;

  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin
    perform public.set_default_vehicle(b_vehicle);
    raise exception 'FAIL: user A set B''s vehicle as default';
  exception when insufficient_privilege then
    null; -- expected
  end;

  reset role;
  raise notice 'PASS: set_default_vehicle keeps exactly one default and refuses others'' vehicles';
end $$;

-- 5. Duplicate registration numbers are refused -------------------------------
do $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    insert into public.vehicles (owner_id, make, model, reg_number)
    values ('aaaaaaaa-0000-0000-0000-000000000001', 'Dup', 'Car', 'mh12ab4521');
    raise exception 'FAIL: a duplicate registration number was accepted';
  exception when unique_violation then
    null; -- expected
  end;

  reset role;
  raise notice 'PASS: duplicate registration numbers are refused';
end $$;

-- 6. Deleting the default promotes another vehicle ----------------------------
do $$
declare defaults int; remaining int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  delete from public.vehicles where make = 'Honda'; -- the current default

  select count(*) into remaining from public.vehicles;
  select count(*) into defaults from public.vehicles where is_default;
  if remaining <> 1 or defaults <> 1 then
    raise exception 'FAIL: expected 1 vehicle that is the default, got % vehicles and % defaults', remaining, defaults;
  end if;

  reset role;
  raise notice 'PASS: deleting the default promotes the remaining vehicle';
end $$;

-- 7. Signed-out callers get nothing -------------------------------------------
do $$
begin
  set local role anon;
  begin
    perform count(*) from public.vehicles;
    raise exception 'FAIL: anon can query vehicles';
  exception when insufficient_privilege then
    null; -- expected
  end;
  reset role;
  raise notice 'PASS: signed-out callers cannot read vehicles';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
