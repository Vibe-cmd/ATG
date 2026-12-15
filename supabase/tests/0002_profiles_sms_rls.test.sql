-- 0002_profiles_sms_rls.test.sql  (Phase 1)
-- Proves the privacy rules of profiles and sms_outbox.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and the final "ALL PASSED".
--
-- Needs migrations 0001 and 0002 applied.

begin;

-- Three throw-away accounts. The sign-up trigger creates their profiles.
insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'test-a@example.invalid', '{"full_name":"Test A","phone":"+919800000001"}'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'test-b@example.invalid', '{"full_name":"Test B","phone":"+919800000002","roles":["admin"]}'),
  ('cccccccc-0000-0000-0000-000000000003', 'test-c@example.invalid', '{"full_name":"Test C"}');

-- Make C an admin the way the README tells a human to (as postgres).
update public.profiles
   set roles = array['client', 'admin']::public.role_t[]
 where id = 'cccccccc-0000-0000-0000-000000000003';

-- Seed one SMS for B (as postgres) so A has something it must not see.
insert into public.sms_outbox (to_user_id, body, kind)
values ('bbbbbbbb-0000-0000-0000-000000000002', 'secret code 111111', 'otp');

-- 1. Sign-up trigger -------------------------------------------------------
do $$
declare p public.profiles;
begin
  select * into p from public.profiles where id = 'aaaaaaaa-0000-0000-0000-000000000001';
  if p.id is null then raise exception 'FAIL: trigger did not create a profile'; end if;
  if p.full_name <> 'Test A' or p.phone <> '+919800000001' then
    raise exception 'FAIL: name or phone not copied from sign-up metadata';
  end if;
  if p.roles <> array['client']::public.role_t[] or p.active_role <> 'client' or p.phone_verified then
    raise exception 'FAIL: new profile must be an unverified client';
  end if;
  -- B tried to smuggle in an admin role through metadata.
  select * into p from public.profiles where id = 'bbbbbbbb-0000-0000-0000-000000000002';
  if 'admin' = any (p.roles) then
    raise exception 'FAIL: roles must never come from sign-up metadata';
  end if;
  raise notice 'PASS: sign-up trigger creates a client profile and ignores role metadata';
end $$;

-- 2. A signed-in user sees only their own profile ---------------------------
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  select count(*) into n from public.profiles;
  if n <> 1 then raise exception 'FAIL: user A sees % profiles, expected 1', n; end if;

  select count(*) into n from public.profiles where id = 'bbbbbbbb-0000-0000-0000-000000000002';
  if n <> 0 then raise exception 'FAIL: user A can read user B''s profile'; end if;

  reset role;
  raise notice 'PASS: users cannot read each other''s profile';
end $$;

-- 3. A cannot change B's profile --------------------------------------------
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  update public.profiles set full_name = 'Hacked' where id = 'bbbbbbbb-0000-0000-0000-000000000002';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: user A updated user B''s profile'; end if;

  reset role;
  raise notice 'PASS: users cannot edit each other''s profile';
end $$;

-- 4. A cannot give themselves a role ----------------------------------------
do $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    update public.profiles set roles = array['client', 'admin']::public.role_t[]
     where id = 'aaaaaaaa-0000-0000-0000-000000000001';
    raise exception 'FAIL: user A changed their own roles';
  exception when insufficient_privilege then
    null; -- expected
  end;

  begin
    update public.profiles set active_role = 'admin'
     where id = 'aaaaaaaa-0000-0000-0000-000000000001';
    raise exception 'FAIL: user A changed active_role directly';
  exception when insufficient_privilege then
    null; -- expected
  end;

  reset role;
  raise notice 'PASS: roles and active_role cannot be edited directly';
end $$;

-- 5. set_active_role refuses roles the user does not hold --------------------
do $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    perform public.set_active_role('admin');
    raise exception 'FAIL: set_active_role gave A an admin session';
  exception when insufficient_privilege then
    null; -- expected
  end;

  begin
    perform public.set_active_role('mechanic');
    raise exception 'FAIL: set_active_role gave A a mechanic session';
  exception when insufficient_privilege then
    null; -- expected
  end;

  perform public.set_active_role('client'); -- allowed

  reset role;
  raise notice 'PASS: set_active_role only allows held roles';
end $$;

-- 6. Admin can switch to admin, and can read every profile -------------------
do $$
declare n int; total int; active public.role_t;
begin
  select count(*) into total from public.profiles;

  perform set_config('request.jwt.claims',
    json_build_object('sub', 'cccccccc-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set local role authenticated;

  if not public.is_admin() then raise exception 'FAIL: is_admin() false for an admin'; end if;
  perform public.set_active_role('admin');
  select active_role into active from public.profiles where id = 'cccccccc-0000-0000-0000-000000000003';
  if active <> 'admin' then raise exception 'FAIL: admin could not switch role'; end if;

  select count(*) into n from public.profiles;
  if n <> total then raise exception 'FAIL: admin sees % of % profiles', n, total; end if;

  reset role;
  raise notice 'PASS: admin switches role and reads all profiles';
end $$;

do $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  if public.is_admin() then raise exception 'FAIL: is_admin() true for a client'; end if;
  reset role;
  raise notice 'PASS: is_admin() is false for a client';
end $$;

-- 7. SMS inbox privacy -------------------------------------------------------
do $$
declare n int; mine uuid;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  -- A can write an SMS to themselves ...
  insert into public.sms_outbox (to_user_id, body, kind)
  values ('aaaaaaaa-0000-0000-0000-000000000001', 'code 222222', 'otp')
  returning id into mine;

  -- ... but not to someone else.
  begin
    insert into public.sms_outbox (to_user_id, body, kind)
    values ('bbbbbbbb-0000-0000-0000-000000000002', 'fake message', 'info');
    raise exception 'FAIL: user A inserted an SMS for user B';
  exception when insufficient_privilege then
    null; -- expected: row level security violation
  end;

  -- A sees only their own SMS, never B's.
  select count(*) into n from public.sms_outbox;
  if n <> 1 then raise exception 'FAIL: user A sees % SMS rows, expected 1', n; end if;
  select count(*) into n from public.sms_outbox where body like '%111111%';
  if n <> 0 then raise exception 'FAIL: user A can read user B''s SMS'; end if;

  -- A can mark their SMS read but cannot rewrite its text.
  update public.sms_outbox set read = true where id = mine;
  begin
    update public.sms_outbox set body = 'edited' where id = mine;
    raise exception 'FAIL: user A edited an SMS body';
  exception when insufficient_privilege then
    null; -- expected
  end;

  -- A cannot mark B's SMS read.
  update public.sms_outbox set read = true where body like '%111111%';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: user A touched user B''s SMS'; end if;

  reset role;
  raise notice 'PASS: users cannot read, write or edit each other''s SMS rows';
end $$;

-- 8. Signed-out (anon) callers get nothing -----------------------------------
do $$
begin
  set local role anon;

  begin
    perform count(*) from public.profiles;
    raise exception 'FAIL: anon can query profiles';
  exception when insufficient_privilege then
    null; -- expected
  end;

  begin
    perform count(*) from public.sms_outbox;
    raise exception 'FAIL: anon can query sms_outbox';
  exception when insufficient_privilege then
    null; -- expected
  end;

  reset role;
  raise notice 'PASS: signed-out callers cannot read profiles or SMS';
end $$;

-- 9. ping() works without signing in -----------------------------------------
do $$
declare res jsonb;
begin
  set local role anon;
  res := public.ping();
  reset role;
  if (res ->> 'ok') is distinct from 'true' or res ->> 'server_time' is null then
    raise exception 'FAIL: ping() did not return ok and a server time';
  end if;
  raise notice 'PASS: ping() works for a signed-out caller';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
