-- 0006_requests.test.sql  (Phase 3)
-- Written before the migration. Proves the request engine: who can read a
-- request, that a candidate sees only the approximate card, that accept is a
-- single winner, that the client's details unlock only after accept, and that
-- only legal status moves are allowed.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0006 applied.
-- Honest limit: one SQL editor session cannot run two statements at the same
-- instant, so section 4 proves "second accept loses" and the conditional-update
-- design. The truly parallel check is scripts in supabase/README.md.
--   A = client Aarav (Baner), B = another client, M1 and M4 = mechanics with
--   logins, M2 = engine mechanic, M3 = 6.7 km away, MS = simulated mechanic.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'req-a@example.invalid',  '{"full_name":"Aarav Kulkarni","phone":"+91 90000 11111"}'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'req-b@example.invalid',  '{"full_name":"Bela Client"}'),
  ('11111111-0000-0000-0000-000000000001', 'req-m1@example.invalid', '{"full_name":"Rahul Patil","phone":"+91 90000 22222"}'),
  ('22222222-0000-0000-0000-000000000002', 'req-m2@example.invalid', '{"full_name":"Engine Esha"}'),
  ('33333333-0000-0000-0000-000000000003', 'req-m3@example.invalid', '{"full_name":"Far Farid"}'),
  ('44444444-0000-0000-0000-000000000004', 'req-m4@example.invalid', '{"full_name":"Imran S."}');

insert into public.profiles (id, full_name, phone) values
  ('55555555-0000-0000-0000-000000000005', 'Bot Bhavesh', '+91 90000 55555');

insert into public.mechanic_profiles
  (user_id, workshop_name, area, specialities, verification, is_online, lat, lng, rating_avg, jobs_count, is_simulated)
values
  ('11111111-0000-0000-0000-000000000001', 'Shivaji Nagar Garage', 'Baner',  array['flat_tyre','dead_battery'], 'approved', true,  18.5680, 73.7868, 4.9, 40, false),
  ('22222222-0000-0000-0000-000000000002', 'Esha Engines',         'Aundh',  array['engine_trouble','towing'],  'approved', true,  18.5590, 73.8100, 4.7, 12, false),
  ('33333333-0000-0000-0000-000000000003', 'Farid Fix',            'Shivajinagar', array['flat_tyre'],          'approved', true,  18.5590, 73.8500, 4.2, 8,  false),
  ('44444444-0000-0000-0000-000000000004', 'Imran Tyres',          'Kothrud',array['flat_tyre'],                'approved', true,  18.5300, 73.7868, 4.7, 20, false),
  ('55555555-0000-0000-0000-000000000005', 'Bot Garage',           'Baner',  array['flat_tyre'],                'approved', true,  18.5590, 73.7600, 4.5, 15, true);

insert into public.vehicles (owner_id, kind, make, model, fuel, reg_number) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'car', 'Maruti', 'Swift', 'petrol', 'MH12 AB 4521'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'bike', 'Honda', 'Activa', 'petrol', 'MH14 CD 7788');

-- Test helpers (they vanish with the transaction).
create function pg_temp.act(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.wipe() returns void language sql as $$
  delete from public.request_candidates; delete from public.service_requests;
$$;
create function pg_temp.vid(owner text) returns uuid language sql as $$
  select id from public.vehicles where owner_id = owner::uuid limit 1
$$;

-- 1. create_request: a searching request with ranked, matching candidates -----
do $$
declare rid uuid; r public.service_requests; names text[]; card jsonb; k text; n int;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(
    p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868,
    p_vehicle_id => pg_temp.vid('aaaaaaaa-0000-0000-0000-00000000000a'),
    p_description => 'Rear left tyre is flat', p_address_text => 'Baner, Pune',
    p_triage => '{"likely_cause":"Puncture"}', p_est_min => 300, p_est_max => 600);
  select * into r from public.service_requests where id = rid;
  reset role;
  perform set_config('t.rid', rid::text, true);

  if r.status <> 'searching' or r.escalation_level <> 0 or r.search_radius_km <> 5
     or r.mechanic_id is not null
     or r.client_id <> 'aaaaaaaa-0000-0000-0000-00000000000a' then
    raise exception 'FAIL: a new request must be searching, level 0, radius 5, unassigned; got %', row_to_json(r);
  end if;
  if exists (select 1 from public.request_start_codes where request_id = rid) then
    raise exception 'FAIL: a start code exists before anyone accepted';
  end if;
  if exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'service_requests' and column_name = 'start_otp') then
    raise exception 'FAIL: the start code must not be a column of service_requests (Realtime would broadcast it)';
  end if;

  -- Candidates: M1, M4 and the simulated mechanic. Not M2 (wrong speciality),
  -- not M3 (6.7 km), nobody offline or the client themselves.
  select array_agg(mechanic_id::text order by score desc) into names from public.request_candidates where request_id = rid;
  if names is null or cardinality(names) <> 3
     or not (names @> array['11111111-0000-0000-0000-000000000001', '44444444-0000-0000-0000-000000000004', '55555555-0000-0000-0000-000000000005']) then
    raise exception 'FAIL: candidates should be M1, M4 and MS, got %', names;
  end if;
  if names[1] <> '11111111-0000-0000-0000-000000000001' then
    raise exception 'FAIL: the closest, best rated mechanic must rank first, got %', names;
  end if;
  select count(*) into n from public.request_candidates where request_id = rid and response <> 'pending';
  if n <> 0 then raise exception 'FAIL: new candidates must be pending'; end if;
  raise notice 'PASS: create_request makes a searching request and ranks the matching mechanics within 5 km';
end $$;

-- 2. The card holds approximate data only -------------------------------------
do $$
declare rid uuid := current_setting('t.rid')::uuid; card jsonb; k text; allowed text[];
begin
  select c.card into card from public.request_candidates c
   where c.request_id = rid and c.mechanic_id = '11111111-0000-0000-0000-000000000001';

  allowed := array['approx_lat','approx_lng','area','client_name','description','distance_km',
                   'eta_min','est_max','est_min','kind','problem','triage','vehicle'];
  for k in select jsonb_object_keys(card) loop
    if not (k = any (allowed)) then raise exception 'FAIL: card carries an unexpected key %', k; end if;
  end loop;
  foreach k in array allowed loop
    if not (card ? k) then raise exception 'FAIL: card is missing %', k; end if;
  end loop;

  if card ->> 'client_name' <> 'Aarav' then raise exception 'FAIL: card shows first name only, got %', card ->> 'client_name'; end if;
  if (card ->> 'distance_km')::numeric <> 1.0 then raise exception 'FAIL: distance is rounded to 0.1 km, got %', card ->> 'distance_km'; end if;
  if card -> 'vehicle' ->> 'model' <> 'Swift' or card -> 'vehicle' ? 'reg_number' then
    raise exception 'FAIL: card vehicle must show make and model but never the registration, got %', card -> 'vehicle';
  end if;
  if card::text like '%MH12%' or card::text like '%90000%' or card::text like '%73.7868%' or card::text like '%18.559%' then
    raise exception 'FAIL: the card leaks a registration, phone or exact coordinate: %', card;
  end if;
  if (card ->> 'approx_lat')::numeric <> 18.56 or (card ->> 'approx_lng')::numeric <> 73.79 then
    raise exception 'FAIL: the approximate pin must be rounded to 0.01 degree, got % %', card ->> 'approx_lat', card ->> 'approx_lng';
  end if;
  raise notice 'PASS: the candidate card has no registration, phone or exact location';
end $$;

-- 3. Privacy and write protection ---------------------------------------------
do $$
declare rid uuid := current_setting('t.rid')::uuid; n int;
begin
  -- M1 is a candidate: sees their card, not the request row, not others' cards.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  select count(*) into n from public.service_requests;
  if n <> 0 then raise exception 'FAIL: a candidate reads % request rows before accept', n; end if;
  select count(*) into n from public.request_candidates;
  if n <> 1 then raise exception 'FAIL: a candidate should see only their own card, sees %', n; end if;
  begin
    perform * from public.request_counterpart(rid);
    raise exception 'FAIL: a candidate unlocked the client details before accept';
  exception when object_not_in_prerequisite_state then null; end;
  begin
    insert into public.service_requests (client_id, kind, problem, client_lat, client_lng)
    values ('11111111-0000-0000-0000-000000000001', 'sos', 'other', 18.5, 73.8);
    raise exception 'FAIL: a user inserted a request directly';
  exception when insufficient_privilege then null; end;
  begin
    update public.request_candidates set response = 'accepted';
    raise exception 'FAIL: a candidate updated their response directly';
  exception when insufficient_privilege then null; end;
  begin
    delete from public.request_candidates;
    raise exception 'FAIL: a candidate deleted candidate rows';
  exception when insufficient_privilege then null; end;
  reset role;

  -- A mechanic who was never offered the request sees nothing.
  perform pg_temp.act('22222222-0000-0000-0000-000000000002');
  set local role authenticated;
  select count(*) into n from public.request_candidates;
  if n <> 0 then raise exception 'FAIL: a mechanic who was not offered the request sees % cards', n; end if;
  select count(*) into n from public.service_requests;
  if n <> 0 then raise exception 'FAIL: an unrelated mechanic reads a request'; end if;
  reset role;

  -- Another client sees nothing of A's request.
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  select count(*) into n from public.service_requests;
  if n <> 0 then raise exception 'FAIL: client B reads A''s request'; end if;
  select count(*) into n from public.request_candidates;
  if n <> 0 then raise exception 'FAIL: client B reads A''s candidates'; end if;
  begin
    perform * from public.request_counterpart(rid);
    raise exception 'FAIL: client B unlocked A''s request';
  exception when object_not_in_prerequisite_state then null; end;
  begin
    perform public.cancel_request(rid, 'nope');
    raise exception 'FAIL: client B cancelled A''s request';
  exception when insufficient_privilege then null; end;
  reset role;

  -- The client sees their own request and all its candidates, but there is
  -- nobody to unlock yet.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin
    perform * from public.request_counterpart(rid);
    raise exception 'FAIL: the client unlocked details before any mechanic accepted';
  exception when object_not_in_prerequisite_state then null; end;
  select count(*) into n from public.service_requests;
  if n <> 1 then raise exception 'FAIL: the client should see their request, sees %', n; end if;
  select count(*) into n from public.request_candidates;
  if n <> 3 then raise exception 'FAIL: the client should see 3 candidates, sees %', n; end if;
  begin
    update public.service_requests set status = 'completed';
    raise exception 'FAIL: the client changed their request status directly';
  exception when insufficient_privilege then null; end;
  reset role;

  -- Signed out: nothing at all.
  set local role anon;
  begin
    perform count(*) from public.service_requests;
    raise exception 'FAIL: anon can query service_requests';
  exception when insufficient_privilege then null; end;
  begin
    perform count(*) from public.request_candidates;
    raise exception 'FAIL: anon can query request_candidates';
  exception when insufficient_privilege then null; end;
  begin
    perform public.accept_request(rid);
    raise exception 'FAIL: anon can call accept_request';
  exception when insufficient_privilege then null; end;
  reset role;
  raise notice 'PASS: a candidate cannot read the request row or exact location, and nobody writes directly';
end $$;

-- 4. accept_request: one winner, details unlock only now ----------------------
do $$
declare rid uuid := current_setting('t.rid')::uuid; r public.service_requests; n int; st text; c record;
begin
  -- A mechanic who was not offered the request cannot accept it.
  perform pg_temp.act('22222222-0000-0000-0000-000000000002');
  set local role authenticated;
  begin
    perform public.accept_request(rid);
    raise exception 'FAIL: a mechanic who was not offered the request accepted it';
  exception when insufficient_privilege then null; end;
  reset role;

  -- The first accept wins.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.accept_request(rid);
  select * into r from public.service_requests where id = rid;   -- readable now
  reset role;
  if r.id is null or r.status <> 'accepted' or r.mechanic_id <> '11111111-0000-0000-0000-000000000001'
     or r.accepted_at is null
     or coalesce((select code from public.request_start_codes where request_id = rid), '') !~ '^[0-9]{4}$' then
    raise exception 'FAIL: accept must assign the mechanic, set accepted_at and a 4-digit start code; got %', row_to_json(r);
  end if;

  -- The second accept loses and nothing changes.
  perform pg_temp.act('44444444-0000-0000-0000-000000000004');
  set local role authenticated;
  begin
    perform public.accept_request(rid);
    raise exception 'FAIL: a second mechanic also accepted';
  exception when object_not_in_prerequisite_state then
    if sqlerrm not like '%already%' then raise exception 'FAIL: the loser should be told it was taken, got %', sqlerrm; end if;
  end;
  reset role;

  select * into r from public.service_requests where id = rid;
  if r.mechanic_id <> '11111111-0000-0000-0000-000000000001' then raise exception 'FAIL: the winner changed'; end if;

  -- Candidate rows: winner accepted, everyone else expired (their card is gone).
  for c in select mechanic_id, response, responded_at from public.request_candidates where request_id = rid loop
    if c.mechanic_id = '11111111-0000-0000-0000-000000000001' then
      if c.response <> 'accepted' or c.responded_at is null then raise exception 'FAIL: the winner row must be accepted'; end if;
    elsif c.response <> 'expired' then
      raise exception 'FAIL: other candidates must be expired, % is %', c.mechanic_id, c.response;
    end if;
  end loop;

  -- The same mechanic cannot accept twice.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin
    perform public.accept_request(rid);
    raise exception 'FAIL: accepting an accepted request succeeded';
  exception when object_not_in_prerequisite_state then null; end;
  reset role;
  raise notice 'PASS: two accepts give exactly one winner; the loser is told and the other cards expire';
end $$;

-- 5. Details unlock after accept, for the two parties only --------------------
do $$
declare rid uuid := current_setting('t.rid')::uuid; cp record;
begin
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  select * into cp from public.request_counterpart(rid);
  reset role;
  if cp.full_name <> 'Aarav Kulkarni' or cp.phone <> '+91 90000 11111'
     or cp.reg_number <> 'MH12 AB 4521' or cp.client_lat <> 18.5590 or cp.client_lng <> 73.7868 then
    raise exception 'FAIL: the mechanic should now see name, phone, registration and exact pin, got %', row_to_json(cp);
  end if;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select * into cp from public.request_counterpart(rid);
  reset role;
  if cp.full_name <> 'Rahul Patil' or cp.workshop_name <> 'Shivaji Nagar Garage' or cp.phone <> '+91 90000 22222' then
    raise exception 'FAIL: the client should see the mechanic, got %', row_to_json(cp);
  end if;
  if cp.reg_number is not null or cp.client_lat is not null then
    raise exception 'FAIL: the client side must not echo the unlocked client fields';
  end if;

  -- The losing mechanic and an outsider still get nothing.
  perform pg_temp.act('44444444-0000-0000-0000-000000000004');
  set local role authenticated;
  begin
    perform * from public.request_counterpart(rid);
    raise exception 'FAIL: the losing mechanic unlocked the details';
  exception when object_not_in_prerequisite_state or insufficient_privilege then null; end;
  reset role;
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  begin
    perform * from public.request_counterpart(rid);
    raise exception 'FAIL: an outsider unlocked the details';
  exception when object_not_in_prerequisite_state or insufficient_privilege then null; end;
  reset role;
  raise notice 'PASS: name, phone, registration and exact pin unlock for the two parties only';
end $$;

-- 5b. The start code is for the client's eyes only ----------------------------------
do $$
declare rid uuid := current_setting('t.rid')::uuid; n int; code text; real_code text;
begin
  select c.code into real_code from public.request_start_codes c where c.request_id = rid;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select c.code into code from public.request_start_codes c where c.request_id = rid;
  reset role;
  if code is distinct from real_code then raise exception 'FAIL: the client must be able to read the start code'; end if;

  -- The assigned mechanic, a losing mechanic and another client all read nothing.
  for n in 1..3 loop
    perform pg_temp.act(case n when 1 then '11111111-0000-0000-0000-000000000001'
                               when 2 then '44444444-0000-0000-0000-000000000004'
                               else 'bbbbbbbb-0000-0000-0000-00000000000b' end);
    set local role authenticated;
    if (select count(*) from public.request_start_codes) <> 0 then
      raise exception 'FAIL: user % reads the client''s start code', n;
    end if;
    begin
      insert into public.request_start_codes (request_id, code) values (gen_random_uuid(), '0000');
      raise exception 'FAIL: user % wrote a start code', n;
    exception when insufficient_privilege then null; end;
    begin
      update public.request_start_codes set code = '0000';
      raise exception 'FAIL: user % changed a start code', n;
    exception when insufficient_privilege then null; end;
    reset role;
  end loop;
  raise notice 'PASS: only the client can read the start code; nobody can write it';
end $$;

-- 6. set_request_status: only legal moves, only the assigned mechanic ---------
do $$
declare rid uuid := current_setting('t.rid')::uuid; r public.service_requests;
begin
  -- The client cannot move the job.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.set_request_status(rid, 'en_route'); raise exception 'FAIL: the client set a status';
  exception when insufficient_privilege then null; end;
  reset role;

  -- Another mechanic cannot.
  perform pg_temp.act('44444444-0000-0000-0000-000000000004');
  set local role authenticated;
  begin perform public.set_request_status(rid, 'en_route'); raise exception 'FAIL: an unassigned mechanic set a status';
  exception when insufficient_privilege then null; end;
  reset role;

  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  -- Skipping a step, going to in_service without the OTP, jumping to completed.
  begin perform public.set_request_status(rid, 'arrived'); raise exception 'FAIL: accepted jumped to arrived';
  exception when object_not_in_prerequisite_state then null; end;
  begin perform public.set_request_status(rid, 'in_service'); raise exception 'FAIL: in_service reached without the OTP';
  exception when object_not_in_prerequisite_state then null; end;
  begin perform public.set_request_status(rid, 'completed'); raise exception 'FAIL: accepted jumped to completed';
  exception when object_not_in_prerequisite_state then null; end;
  begin perform public.set_request_status(rid, 'searching'); raise exception 'FAIL: went back to searching';
  exception when object_not_in_prerequisite_state then null; end;
  begin perform public.set_request_status(rid, 'cancelled'); raise exception 'FAIL: mechanic cancelled through set_request_status';
  exception when object_not_in_prerequisite_state then null; end;

  perform public.set_request_status(rid, 'en_route');
  begin perform public.set_request_status(rid, 'accepted'); raise exception 'FAIL: moved backwards';
  exception when object_not_in_prerequisite_state then null; end;
  perform public.set_request_status(rid, 'arrived');
  begin perform public.set_request_status(rid, 'in_service'); raise exception 'FAIL: arrived to in_service without the OTP';
  exception when object_not_in_prerequisite_state then null; end;
  begin perform public.set_request_status(rid, 'completed'); raise exception 'FAIL: arrived jumped to completed';
  exception when object_not_in_prerequisite_state then null; end;
  reset role;

  select * into r from public.service_requests where id = rid;
  if r.status <> 'arrived' or r.arrived_at is null then raise exception 'FAIL: expected arrived with arrived_at set, got %', row_to_json(r); end if;

  -- Terminal states cannot move.
  update public.service_requests set status = 'completed', completed_at = now() where id = rid;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.set_request_status(rid, 'arrived'); raise exception 'FAIL: a completed request moved';
  exception when object_not_in_prerequisite_state then null; end;
  reset role;
  raise notice 'PASS: only the assigned mechanic moves a request, one legal step at a time; in_service needs the OTP';
end $$;

-- 7. One active request per client, one active job per mechanic ----------------
do $$
declare rid uuid; rid2 uuid;
begin
  perform pg_temp.wipe();

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  begin
    perform public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
    raise exception 'FAIL: a client opened a second active request';
  exception when object_not_in_prerequisite_state then
    if sqlerrm not like '%already%' then raise exception 'FAIL: wrong message: %', sqlerrm; end if;
  end;
  reset role;

  -- M1 takes it; then client B asks and M1 cannot take a second job.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.accept_request(rid);
  reset role;

  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  rid2 := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5600, p_lng => 73.7870);
  reset role;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin
    perform public.accept_request(rid2);
    raise exception 'FAIL: a mechanic with an active job accepted another';
  exception when object_not_in_prerequisite_state then
    if sqlerrm not like '%active job%' then raise exception 'FAIL: wrong message: %', sqlerrm; end if;
  end;
  reset role;
  raise notice 'PASS: one active request per client and one active job per mechanic';
end $$;

-- 8. decline_request -----------------------------------------------------------
do $$
declare rid uuid; r text; n int;
begin
  perform pg_temp.wipe();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  reset role;

  perform pg_temp.act('44444444-0000-0000-0000-000000000004');
  set local role authenticated;
  perform public.decline_request(rid);
  select response::text into r from public.request_candidates where request_id = rid;
  reset role;
  if r <> 'declined' then raise exception 'FAIL: decline should mark the card declined, got %', r; end if;

  select count(*) into n from public.request_candidates where request_id = rid and response = 'pending';
  if n <> 2 then raise exception 'FAIL: declining must not touch other candidates (pending: %)', n; end if;
  if (select status from public.service_requests where id = rid) <> 'searching' then
    raise exception 'FAIL: a decline must not change the request';
  end if;

  -- A declined mechanic can no longer accept.
  perform pg_temp.act('44444444-0000-0000-0000-000000000004');
  set local role authenticated;
  begin
    perform public.accept_request(rid);
    raise exception 'FAIL: a declined candidate accepted';
  exception when insufficient_privilege or object_not_in_prerequisite_state then null; end;
  -- Someone who was never offered it cannot decline it.
  reset role;
  perform pg_temp.act('22222222-0000-0000-0000-000000000002');
  set local role authenticated;
  begin
    perform public.decline_request(rid);
    raise exception 'FAIL: a stranger declined a request';
  exception when insufficient_privilege then null; end;
  reset role;
  raise notice 'PASS: a mechanic declines only their own card, and a declined card cannot accept';
end $$;

-- 9. escalate_request: widen the radius, then offer tow or helpline ------------
do $$
declare rid uuid; r public.service_requests; res jsonb; n int;
begin
  perform pg_temp.wipe();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  reset role;
  select count(*) into n from public.request_candidates where request_id = rid;
  if n <> 3 then raise exception 'FAIL: expected 3 candidates at 5 km, got %', n; end if;

  -- Only the client may escalate.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.escalate_request(rid); raise exception 'FAIL: a mechanic escalated the request';
  exception when insufficient_privilege then null; end;
  reset role;

  -- Level 0 to 1: radius 10 km, Far Farid (6.7 km) joins, nobody is removed.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  res := public.escalate_request(rid);
  reset role;
  select * into r from public.service_requests where id = rid;
  if r.escalation_level <> 1 or r.search_radius_km <> 10 or r.status <> 'searching' then
    raise exception 'FAIL: level 1 should be radius 10 and still searching, got %', row_to_json(r);
  end if;
  if (res ->> 'level')::int <> 1 or (res ->> 'radius_km')::numeric <> 10 or (res ->> 'new_candidates')::int <> 1 then
    raise exception 'FAIL: escalate result is wrong: %', res;
  end if;
  select count(*) into n from public.request_candidates where request_id = rid;
  if n <> 4 then raise exception 'FAIL: expected 4 candidates after widening, got %', n; end if;
  if not exists (select 1 from public.request_candidates where request_id = rid and mechanic_id = '33333333-0000-0000-0000-000000000003' and response = 'pending') then
    raise exception 'FAIL: the 6.7 km mechanic should now hold a pending card';
  end if;

  -- Level 1 to 2: the tow or helpline offer. No new candidates, stays open.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  res := public.escalate_request(rid);
  reset role;
  select * into r from public.service_requests where id = rid;
  if r.escalation_level <> 2 or r.status <> 'searching' or (res ->> 'new_candidates')::int <> 0 then
    raise exception 'FAIL: level 2 is an offer only and the request stays open, got % %', row_to_json(r), res;
  end if;

  -- Past level 2 nothing changes.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  res := public.escalate_request(rid);
  reset role;
  if (select escalation_level from public.service_requests where id = rid) <> 2 then
    raise exception 'FAIL: the level must stop at 2';
  end if;

  -- After an accept, escalation is refused.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.accept_request(rid);
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.escalate_request(rid); raise exception 'FAIL: escalated an accepted request';
  exception when object_not_in_prerequisite_state then null; end;
  reset role;
  raise notice 'PASS: escalation widens to 10 km, then offers tow or helpline, and stops after accept';
end $$;

-- 10. cancel_request -------------------------------------------------------------
do $$
declare rid uuid; r public.service_requests; n int;
begin
  perform pg_temp.wipe();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  perform public.cancel_request(rid, 'Fixed it myself');
  reset role;
  select * into r from public.service_requests where id = rid;
  if r.status <> 'cancelled' or r.cancelled_reason <> 'Fixed it myself' then
    raise exception 'FAIL: cancel should set status and reason, got %', row_to_json(r);
  end if;
  select count(*) into n from public.request_candidates where request_id = rid and response = 'pending';
  if n <> 0 then raise exception 'FAIL: cancelling must expire the pending cards, % remain', n; end if;

  -- A cancelled request cannot be accepted, and the client can ask again.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.accept_request(rid); raise exception 'FAIL: accepted a cancelled request';
  exception when object_not_in_prerequisite_state or insufficient_privilege then null; end;
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  reset role;

  -- Cancelling an accepted request is allowed; once the job is under way it is not.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.accept_request(rid);
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.cancel_request(rid, null);
  reset role;
  if (select status from public.service_requests where id = rid) <> 'cancelled' then
    raise exception 'FAIL: an accepted request should be cancellable by the client';
  end if;

  -- Once cancelled, neither side can read the other's details any more.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform * from public.request_counterpart(rid); raise exception 'FAIL: the mechanic still unlocks a cancelled request';
  exception when object_not_in_prerequisite_state then null; end;
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform * from public.request_counterpart(rid); raise exception 'FAIL: the client still unlocks a cancelled request';
  exception when object_not_in_prerequisite_state then null; end;
  reset role;

  update public.service_requests set status = 'in_service' where id = rid;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.cancel_request(rid, null); raise exception 'FAIL: cancelled a job that is in service';
  exception when object_not_in_prerequisite_state then null; end;
  reset role;

  -- The assigned mechanic cannot cancel the client's request.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.cancel_request(rid, null); raise exception 'FAIL: the mechanic cancelled the client''s request';
  exception when insufficient_privilege then null; end;
  reset role;
  raise notice 'PASS: only the client cancels, before the job starts, and cards expire';
end $$;

-- 11. create_request input and targeting ----------------------------------------
do $$
declare rid uuid; n int; names text[];
begin
  perform pg_temp.wipe();
  -- B's vehicle id is looked up as the owner of the data (A cannot see it).
  perform set_config('t.bveh', pg_temp.vid('bbbbbbbb-0000-0000-0000-00000000000b')::text, true);
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;

  begin perform public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 95, p_lng => 73.7868);
    raise exception 'FAIL: latitude 95 accepted'; exception when invalid_parameter_value then null; end;
  begin perform public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5, p_lng => 73.7, p_est_min => 700, p_est_max => 400);
    raise exception 'FAIL: estimate min above max accepted'; exception when invalid_parameter_value then null; end;
  begin perform public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5, p_lng => 73.7, p_search_radius_km => 80);
    raise exception 'FAIL: radius 80 accepted'; exception when invalid_parameter_value then null; end;
  -- B's vehicle is not A's to use.
  begin perform public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5, p_lng => 73.7,
                                      p_vehicle_id => current_setting('t.bveh')::uuid);
    raise exception 'FAIL: used another person''s vehicle'; exception when insufficient_privilege then null; end;
  -- Targets must be online, approved and within the radius.
  begin perform public.create_request(p_kind => 'booking', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868,
                                      p_target_mechanic_id => '33333333-0000-0000-0000-000000000003');
    raise exception 'FAIL: targeted a mechanic 6.7 km away with a 5 km radius'; exception when object_not_in_prerequisite_state then null; end;

  -- A targeted booking goes to that mechanic only, even without a speciality match.
  rid := public.create_request(p_kind => 'booking', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868,
                               p_target_mechanic_id => '22222222-0000-0000-0000-000000000002');
  reset role;
  select array_agg(mechanic_id::text) into names from public.request_candidates where request_id = rid;
  if names <> array['22222222-0000-0000-0000-000000000002'] then
    raise exception 'FAIL: a targeted request goes to the chosen mechanic only, got %', names;
  end if;

  -- The client cannot also be their own candidate.
  perform pg_temp.wipe();
  insert into public.mechanic_profiles (user_id, workshop_name, specialities, verification, is_online, lat, lng)
  values ('bbbbbbbb-0000-0000-0000-00000000000b', 'Bela Garage', array['flat_tyre'], 'approved', true, 18.5600, 73.7870);
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5600, p_lng => 73.7870);
  reset role;
  if exists (select 1 from public.request_candidates where request_id = rid and mechanic_id = 'bbbbbbbb-0000-0000-0000-00000000000b') then
    raise exception 'FAIL: a person was offered their own request';
  end if;

  -- With no mechanic nearby the request still exists, ready to escalate.
  perform pg_temp.wipe();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 19.5, p_lng => 74.5);
  reset role;
  select count(*) into n from public.request_candidates where request_id = rid;
  if n <> 0 or (select status from public.service_requests where id = rid) <> 'searching' then
    raise exception 'FAIL: a request with no mechanic nearby must stay searching with no candidates';
  end if;

  -- Not signed in.
  reset role;
  perform set_config('request.jwt.claims', '', true);
  set local role authenticated;
  begin perform public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5, p_lng => 73.7);
    raise exception 'FAIL: created a request with no user';
  exception when invalid_authorization_specification then null; end;
  reset role;
  raise notice 'PASS: create_request validates input, targets one mechanic, and never offers a request to its owner';
end $$;

-- 12. demo_bot_act: a simulated mechanic accepts, nobody else --------------------
do $$
declare rid uuid; r public.service_requests;
begin
  perform pg_temp.wipe();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  reset role;

  -- Only the client of the request may ask for it.
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  begin perform public.demo_bot_act(rid, 'accept'); raise exception 'FAIL: another client drove the bot';
  exception when insufficient_privilege then null; end;
  reset role;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.demo_bot_act(rid, 'accept'); raise exception 'FAIL: a mechanic drove the bot';
  exception when insufficient_privilege then null; end;
  reset role;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.demo_bot_act(rid, 'explode'); raise exception 'FAIL: unknown bot action accepted';
  exception when invalid_parameter_value then null; end;

  -- With a real mechanic only (no simulated candidate) the bot refuses.
  reset role;
  update public.mechanic_profiles set is_simulated = false where user_id = '55555555-0000-0000-0000-000000000005';
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.demo_bot_act(rid, 'accept'); raise exception 'FAIL: the bot accepted for a real mechanic';
  exception when object_not_in_prerequisite_state then null; end;
  reset role;
  if (select status from public.service_requests where id = rid) <> 'searching' then
    raise exception 'FAIL: a refused bot must leave the request searching';
  end if;

  -- With the simulated mechanic restored it accepts, like a real accept.
  update public.mechanic_profiles set is_simulated = true where user_id = '55555555-0000-0000-0000-000000000005';
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.demo_bot_act(rid, 'accept');
  reset role;
  select * into r from public.service_requests where id = rid;
  if r.status <> 'accepted' or r.mechanic_id <> '55555555-0000-0000-0000-000000000005'
     or coalesce((select code from public.request_start_codes where request_id = rid), '') !~ '^[0-9]{4}$' then
    raise exception 'FAIL: the bot should accept as the simulated mechanic, got %', row_to_json(r);
  end if;
  if exists (select 1 from public.request_candidates where request_id = rid and mechanic_id <> r.mechanic_id and response <> 'expired') then
    raise exception 'FAIL: a bot accept must expire the other cards';
  end if;
  raise notice 'PASS: demo_bot_act accepts only as a simulated mechanic and only for the request''s client';
end $$;

-- 13. Response speed feeds the ranking --------------------------------------------
do $$
declare rs numeric; rs4 numeric; s numeric;
begin
  perform pg_temp.wipe();
  -- Two answered requests for M1: 10 s and 30 s, so the average is 20 s.
  insert into public.service_requests (id, client_id, kind, problem, client_lat, client_lng, status) values
    ('f0000000-0000-0000-0000-000000000001', 'bbbbbbbb-0000-0000-0000-00000000000b', 'sos', 'other', 18.5, 73.8, 'completed'),
    ('f0000000-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-00000000000b', 'sos', 'other', 18.5, 73.8, 'completed');
  insert into public.request_candidates (request_id, mechanic_id, distance_km, score, card, notified_at, response, responded_at) values
    ('f0000000-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000001', 1, 0.5, '{}', '2026-01-01 10:00:00+00', 'accepted', '2026-01-01 10:00:10+00'),
    ('f0000000-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000001', 1, 0.5, '{}', '2026-01-02 10:00:00+00', 'declined', '2026-01-02 10:00:30+00'),
    -- Expired cards are not an answer and must not count.
    ('f0000000-0000-0000-0000-000000000001', '44444444-0000-0000-0000-000000000004', 1, 0.5, '{}', '2026-01-01 10:00:00+00', 'expired', '2026-01-01 10:05:00+00');

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select response_speed, score into rs, s from public.nearby_mechanics(18.5590, 73.7868, 5, 'flat_tyre') where user_id = '11111111-0000-0000-0000-000000000001';
  select response_speed into rs4 from public.nearby_mechanics(18.5590, 73.7868, 5, 'flat_tyre') where user_id = '44444444-0000-0000-0000-000000000004';
  reset role;
  -- 1 - 20/120 = 0.8333. Imran has only an expired card, so he has no history: 0.5.
  if abs(rs - 0.8333) > 0.0001 then raise exception 'FAIL: M1 response speed should be 0.8333, got %', rs; end if;
  if abs(rs4 - 0.5) > 0.0001 then raise exception 'FAIL: no answered history means 0.5, got %', rs4; end if;
  -- 0.45*(1-1.000756/5) + 0.25*0.98 + 0.20 + 0.10*0.8333 = 0.888265, rounded 0.8883
  if abs(s - 0.8883) > 0.00006 then raise exception 'FAIL: score with response history should be 0.8883, got %', s; end if;
  raise notice 'PASS: response speed comes from answered cards and feeds the score';
end $$;

-- 14. Grants, helpers, realtime -----------------------------------------------------
do $$
declare n int;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public._accept_request_as('f0000000-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000001');
    raise exception 'FAIL: a client can call the internal accept helper';
  exception when insufficient_privilege then null; end;
  reset role;

  set local role anon;
  begin perform public.create_request(p_kind => 'sos', p_problem => 'other', p_lat => 18.5, p_lng => 73.8);
    raise exception 'FAIL: anon can create a request';
  exception when insufficient_privilege then null; end;
  begin perform public.demo_bot_act('f0000000-0000-0000-0000-000000000001', 'accept');
    raise exception 'FAIL: anon can drive the bot';
  exception when insufficient_privilege then null; end;
  reset role;

  -- The tables stream to the apps through Realtime (row level security still applies).
  select count(*) into n from pg_publication_tables
   where pubname = 'supabase_realtime' and schemaname = 'public'
     and tablename in ('service_requests', 'request_candidates');
  if n <> 2 then raise exception 'FAIL: service_requests and request_candidates must be in the realtime publication, found %', n; end if;
  raise notice 'PASS: helpers are closed to clients, anon is locked out, both tables stream through Realtime';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
