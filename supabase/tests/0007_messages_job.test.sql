-- 0007_messages_job.test.sql  (Phase 4)
-- Written before the migration. Proves chat (parties only, active jobs only),
-- the start code check (right job step, right person, wrong codes counted and
-- locked), and the mechanic's saved position.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0007 applied.
--   A = client, B = another client, M1 = the mechanic who gets the job,
--   M2 = another approved mechanic.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'job-a@example.invalid',  '{"full_name":"Aarav Kulkarni"}'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'job-b@example.invalid',  '{"full_name":"Bela Client"}'),
  ('11111111-0000-0000-0000-000000000001', 'job-m1@example.invalid', '{"full_name":"Rahul Patil"}'),
  ('22222222-0000-0000-0000-000000000002', 'job-m2@example.invalid', '{"full_name":"Imran S."}');

insert into public.mechanic_profiles
  (user_id, workshop_name, area, specialities, verification, is_online, lat, lng)
values
  ('11111111-0000-0000-0000-000000000001', 'Shivaji Nagar Garage', 'Baner', array['flat_tyre'], 'approved', true, 18.5680, 73.7868),
  ('22222222-0000-0000-0000-000000000002', 'Imran Tyres',          'Baner', array['flat_tyre'], 'approved', true, 18.5600, 73.7900);

create function pg_temp.act(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true)
$$;

-- One request per scenario. A creates it, M1 accepts it. Returns its id.
create function pg_temp.fresh() returns uuid language plpgsql as $$
declare rid uuid;
begin
  delete from public.service_requests;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  reset role;
  return rid;
end $$;
create function pg_temp.accepted() returns uuid language plpgsql as $$
declare rid uuid := pg_temp.fresh();
begin
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.accept_request(rid);
  reset role;
  return rid;
end $$;
create function pg_temp.step(u text, rid uuid, s public.request_status_t) returns void language plpgsql as $$
begin
  perform pg_temp.act(u);
  set local role authenticated;
  perform public.set_request_status(rid, s);
  reset role;
end $$;
create function pg_temp.code(rid uuid) returns text language sql as $$
  select code from public.request_start_codes where request_id = rid
$$;

-- 1. Chat: the two parties, once a mechanic has accepted --------------------
do $$
declare rid uuid; n int; mid uuid; err text;
begin
  rid := pg_temp.fresh();

  -- While searching nobody can chat: there is no mechanic yet.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.send_message(rid, 'hello?');
    raise exception 'FAIL: chat opened before a mechanic accepted';
  exception when sqlstate '55000' then null; end;
  reset role;

  rid := pg_temp.accepted();

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  mid := public.send_message(rid, '  I am by the petrol pump  ');
  reset role;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.send_message(rid, 'On my way');
  reset role;

  select count(*) into n from public.messages where request_id = rid;
  if n <> 2 then raise exception 'FAIL: expected 2 messages, found %', n; end if;
  if (select body from public.messages where id = mid) <> 'I am by the petrol pump' then
    raise exception 'FAIL: the message body should be trimmed';
  end if;
  if exists (select 1 from public.messages where request_id = rid and read_at is not null) then
    raise exception 'FAIL: a new message must be unread';
  end if;

  -- Bad bodies and strangers.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.send_message(rid, '   ');
    raise exception 'FAIL: a blank message was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.send_message(rid, repeat('x', 1001));
    raise exception 'FAIL: a 1001 character message was accepted';
  exception when sqlstate '22023' then null; end;
  reset role;

  foreach err in array array['bbbbbbbb-0000-0000-0000-00000000000b', '22222222-0000-0000-0000-000000000002'] loop
    perform pg_temp.act(err);
    set local role authenticated;
    begin perform public.send_message(rid, 'hi');
      raise exception 'FAIL: a stranger sent a message on someone else''s job (%)', err;
    exception when sqlstate '42501' then null; end;
    reset role;
  end loop;

  raise notice 'PASS: chat opens when a mechanic accepts; only the two parties send; bodies are trimmed and limited';
end $$;

-- 2. Chat privacy: read, and no direct writes ---------------------------------
do $$
declare rid uuid; n int;
begin
  select request_id into rid from public.messages limit 1;

  -- Both parties read; strangers and anon read nothing.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  select count(*) into n from public.messages;
  if n <> 2 then raise exception 'FAIL: the mechanic should read 2 messages, reads %', n; end if;
  reset role;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select count(*) into n from public.messages;
  if n <> 2 then raise exception 'FAIL: the client should read 2 messages, reads %', n; end if;
  reset role;

  foreach rid in array array['bbbbbbbb-0000-0000-0000-00000000000b'::uuid, '22222222-0000-0000-0000-000000000002'::uuid] loop
    perform pg_temp.act(rid::text);
    set local role authenticated;
    select count(*) into n from public.messages;
    if n <> 0 then raise exception 'FAIL: a stranger reads % messages', n; end if;
    reset role;
  end loop;

  set local role anon;
  begin
    select count(*) into n from public.messages;
    raise exception 'FAIL: anon can select messages';
  exception when insufficient_privilege then null; end;
  reset role;

  -- Nobody writes the table directly.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin
    insert into public.messages (request_id, sender_id, body)
    select request_id, 'aaaaaaaa-0000-0000-0000-00000000000a', 'sneaky' from public.messages limit 1;
    raise exception 'FAIL: a client inserted into messages directly';
  exception when insufficient_privilege then null; end;
  begin
    update public.messages set body = 'edited';
    raise exception 'FAIL: a client edited a message';
  exception when insufficient_privilege then null; end;
  begin
    delete from public.messages;
    raise exception 'FAIL: a client deleted messages';
  exception when insufficient_privilege then null; end;
  reset role;
  raise notice 'PASS: only the parties read messages, and nobody writes the table directly';
end $$;

-- 3. Read ticks ---------------------------------------------------------------
do $$
declare rid uuid; n int;
begin
  select request_id into rid from public.messages limit 1;

  -- The mechanic reads: only the client's message gets a tick.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  n := public.mark_messages_read(rid);
  reset role;
  if n <> 1 then raise exception 'FAIL: mark_messages_read should mark 1 message, marked %', n; end if;
  if not exists (select 1 from public.messages where sender_id = 'aaaaaaaa-0000-0000-0000-00000000000a' and read_at is not null) then
    raise exception 'FAIL: the client''s message should now be read';
  end if;
  if exists (select 1 from public.messages where sender_id = '11111111-0000-0000-0000-000000000001' and read_at is not null) then
    raise exception 'FAIL: the mechanic''s own message must not be marked read by the mechanic';
  end if;

  -- Marking again changes nothing.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  n := public.mark_messages_read(rid);
  reset role;
  if n <> 0 then raise exception 'FAIL: nothing new to mark, marked %', n; end if;

  -- A stranger cannot.
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  begin perform public.mark_messages_read(rid);
    raise exception 'FAIL: a stranger marked messages read';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: read ticks are set by the other party only, once';
end $$;

-- 4. Chat closes when the job ends --------------------------------------------
do $$
declare rid uuid; n int; code_ text;
begin
  rid := pg_temp.accepted();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.send_message(rid, 'before');
  perform public.cancel_request(rid, 'changed my mind');
  begin perform public.send_message(rid, 'after cancel');
    raise exception 'FAIL: chat stayed open after the request was cancelled';
  exception when sqlstate '55000' then null; end;
  select count(*) into n from public.messages where request_id = rid;
  reset role;
  if n <> 1 then raise exception 'FAIL: the history stays readable after cancel, found % messages', n; end if;

  -- A completed job: walk it through with the start code, then complete.
  rid := pg_temp.accepted();
  perform pg_temp.step('11111111-0000-0000-0000-000000000001', rid, 'en_route');
  perform pg_temp.step('11111111-0000-0000-0000-000000000001', rid, 'arrived');
  code_ := pg_temp.code(rid);
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.verify_start_otp(rid, code_);
  reset role;
  perform pg_temp.step('11111111-0000-0000-0000-000000000001', rid, 'completed');
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.send_message(rid, 'after done');
    raise exception 'FAIL: chat stayed open after the job was completed';
  exception when sqlstate '55000' then null; end;
  reset role;
  raise notice 'PASS: chat is closed on cancelled and completed jobs, and the history stays readable';
end $$;

-- 5. verify_start_otp: who, when, and what a wrong code does --------------------
do $$
declare rid uuid; res jsonb; real_code text; wrong text; st public.request_status_t; i int;
begin
  rid := pg_temp.accepted();
  real_code := pg_temp.code(rid);
  wrong := case when real_code = '1234' then '4321' else '1234' end;

  -- Not yet arrived: refused, and the code is not even looked at.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.verify_start_otp(rid, real_code);
    raise exception 'FAIL: the job started before the mechanic arrived';
  exception when sqlstate '55000' then null; end;
  reset role;
  perform pg_temp.step('11111111-0000-0000-0000-000000000001', rid, 'en_route');
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.verify_start_otp(rid, real_code);
    raise exception 'FAIL: the job started while still en route';
  exception when sqlstate '55000' then null; end;
  reset role;
  perform pg_temp.step('11111111-0000-0000-0000-000000000001', rid, 'arrived');

  -- The wrong person cannot try.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.verify_start_otp(rid, real_code);
    raise exception 'FAIL: the client verified their own start code';
  exception when sqlstate '42501' then null; end;
  reset role;
  perform pg_temp.act('22222222-0000-0000-0000-000000000002');
  set local role authenticated;
  begin perform public.verify_start_otp(rid, real_code);
    raise exception 'FAIL: another mechanic verified the start code';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- A malformed code is a mistake, not an attempt.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.verify_start_otp(rid, '12a4');
    raise exception 'FAIL: a non-numeric code was accepted as input';
  exception when sqlstate '22023' then null; end;
  begin perform public.verify_start_otp(rid, '123');
    raise exception 'FAIL: a three digit code was accepted as input';
  exception when sqlstate '22023' then null; end;

  -- A wrong code is rejected and counted; the job does not start.
  res := public.verify_start_otp(rid, wrong);
  reset role;
  if (res ->> 'ok')::boolean is distinct from false or (res ->> 'attempts_left')::int <> 4 then
    raise exception 'FAIL: a wrong code should answer ok=false with 4 tries left, got %', res;
  end if;
  select status into st from public.service_requests where id = rid;
  if st <> 'arrived' then raise exception 'FAIL: a wrong code moved the job to %', st; end if;
  if exists (select 1 from public.service_requests where id = rid and started_at is not null) then
    raise exception 'FAIL: started_at was set by a wrong code';
  end if;

  -- The counter survives (the failed attempt was saved, not rolled back).
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  res := public.verify_start_otp(rid, wrong);
  reset role;
  if (res ->> 'attempts_left')::int <> 3 then
    raise exception 'FAIL: the second wrong code should leave 3 tries, got %', res;
  end if;

  -- The right code now works and starts the job.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  res := public.verify_start_otp(rid, real_code);
  reset role;
  if (res ->> 'ok')::boolean is distinct from true then raise exception 'FAIL: the right code was refused: %', res; end if;
  select status into st from public.service_requests where id = rid;
  if st <> 'in_service' then raise exception 'FAIL: the right code should start the job, status is %', st; end if;
  if not exists (select 1 from public.service_requests where id = rid and started_at is not null) then
    raise exception 'FAIL: started_at should be set';
  end if;

  -- Starting twice is refused.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.verify_start_otp(rid, real_code);
    raise exception 'FAIL: the job was started twice';
  exception when sqlstate '55000' then null; end;
  reset role;
  raise notice 'PASS: the start code works only for the assigned mechanic, once, at the arrived step; wrong codes are counted';
end $$;

-- 6. Wrong codes lock the job for a minute, then it recovers --------------------
do $$
declare rid uuid; res jsonb; real_code text; wrong text; i int;
begin
  rid := pg_temp.accepted();
  real_code := pg_temp.code(rid);
  wrong := case when real_code = '1234' then '4321' else '1234' end;
  perform pg_temp.step('11111111-0000-0000-0000-000000000001', rid, 'en_route');
  perform pg_temp.step('11111111-0000-0000-0000-000000000001', rid, 'arrived');

  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  for i in 1..5 loop res := public.verify_start_otp(rid, wrong); end loop;
  reset role;
  if (res ->> 'ok')::boolean is distinct from false or (res ->> 'locked_seconds')::int is null or (res ->> 'locked_seconds')::int < 1 then
    raise exception 'FAIL: the fifth wrong code should lock the job, got %', res;
  end if;

  -- Locked: even the right code is refused.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.verify_start_otp(rid, real_code);
    raise exception 'FAIL: the right code worked while the job was locked';
  exception when sqlstate '55000' then null; end;
  reset role;
  if exists (select 1 from public.service_requests where id = rid and status = 'in_service') then
    raise exception 'FAIL: the job started while locked';
  end if;

  -- After the lock runs out the right code works again.
  update public.request_start_codes set locked_until = now() - interval '1 second' where request_id = rid;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  res := public.verify_start_otp(rid, real_code);
  reset role;
  if (res ->> 'ok')::boolean is distinct from true then raise exception 'FAIL: the right code should work after the lock, got %', res; end if;
  raise notice 'PASS: five wrong codes lock the job for a minute; the right code works afterwards';
end $$;

-- 7. The start code stays hidden from the mechanic ------------------------------
do $$
declare rid uuid; n int;
begin
  rid := pg_temp.accepted();
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  select count(*) into n from public.request_start_codes;
  reset role;
  if n <> 0 then raise exception 'FAIL: the mechanic can read the start code table'; end if;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select count(*) into n from public.request_start_codes where request_id = rid;
  reset role;
  if n <> 1 then raise exception 'FAIL: the client must read their start code'; end if;
  raise notice 'PASS: the client reads the start code and the mechanic does not';
end $$;

-- 8. save_mechanic_position -----------------------------------------------------
do $$
declare lat0 double precision; lng0 double precision;
begin
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.save_mechanic_position(18.5612, 73.8045);
  reset role;
  select lat, lng into lat0, lng0 from public.mechanic_profiles where user_id = '11111111-0000-0000-0000-000000000001';
  if lat0 <> 18.5612 or lng0 <> 73.8045 then raise exception 'FAIL: the position was not saved: % %', lat0, lng0; end if;
  if (select last_seen from public.mechanic_profiles where user_id = '11111111-0000-0000-0000-000000000001') < now() - interval '1 minute' then
    raise exception 'FAIL: last_seen should be updated';
  end if;

  -- Out-of-range and not-a-mechanic.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.save_mechanic_position(91, 73.8);
    raise exception 'FAIL: latitude 91 was accepted';
  exception when sqlstate '22023' then null; end;
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.save_mechanic_position(18.5, 73.8);
    raise exception 'FAIL: a client without a mechanic profile saved a position';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- Suspended: no longer saves.
  update public.mechanic_profiles set verification = 'suspended', is_online = false
   where user_id = '22222222-0000-0000-0000-000000000002';
  perform pg_temp.act('22222222-0000-0000-0000-000000000002');
  set local role authenticated;
  begin perform public.save_mechanic_position(18.5, 73.8);
    raise exception 'FAIL: a suspended mechanic saved a position';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: only an approved mechanic saves a valid position';
end $$;

-- 9. Access and Realtime ---------------------------------------------------------
do $$
declare n int;
begin
  set local role anon;
  begin perform public.send_message('f0000000-0000-0000-0000-000000000001', 'x');
    raise exception 'FAIL: anon can send a message';
  exception when insufficient_privilege then null; end;
  begin perform public.verify_start_otp('f0000000-0000-0000-0000-000000000001', '1234');
    raise exception 'FAIL: anon can verify a start code';
  exception when insufficient_privilege then null; end;
  begin perform public.save_mechanic_position(18.5, 73.8);
    raise exception 'FAIL: anon can save a position';
  exception when insufficient_privilege then null; end;
  reset role;

  select count(*) into n from pg_publication_tables
   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages';
  if n <> 1 then raise exception 'FAIL: messages must be in the realtime publication'; end if;
  raise notice 'PASS: anon is locked out and messages stream through Realtime';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
