-- ---------------------------------------------------------------------------
-- 0013_demo.test.sql  (Phase 6, Demo Director)
-- Written before the migration. Proves the demo side:
--   * demo_registry (which accounts the Director may wipe) is private: nobody
--     reads or writes it through the API, not even an admin;
--   * demo_seed (admin only) registers the simulated mechanics as bots with a
--     baseline and brings them online; it can be run again;
--   * demo_bot_act drives a simulated mechanic through accept, en route,
--     arrived, start, quote and complete, only for the client of the request,
--     only for simulated mechanics, and only in the legal order; the caller's
--     identity is back to normal afterwards;
--   * demo_reset (admin only) wipes the demo accounts' requests, quotes,
--     payments, reviews, messages, emergency and crash events and SMS, puts
--     the bots' ratings, the fuel rates and the presenter's roles back, leaves
--     every other user's data alone, and takes well under 10 seconds;
--   * each of the five scenes runs start to finish and leaves the database
--     exactly as it found it, TWICE IN A ROW, with a reset in between.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0013 applied. Run it on a project that has no real
-- demo accounts registered, or on the local engine (tools/sql_local).
--   C = demo_client, P = presenter (client + admin at rest), AD = demo_admin,
--   DM = demo_mechanic, S = a stranger (not in the registry), RM = a real
--   mechanic, B1 and B2 = simulated mechanics.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('c1000000-0000-4000-8000-0000000000c1', 'dm-c@example.invalid',  '{"full_name":"Demo Client"}'),
  ('c1000000-0000-4000-8000-0000000000e1', 'dm-p@example.invalid',  '{"full_name":"Demo Presenter"}'),
  ('c1000000-0000-4000-8000-0000000000ad', 'dm-ad@example.invalid', '{"full_name":"Demo Admin"}'),
  ('c1000000-0000-4000-8000-0000000000d1', 'dm-dm@example.invalid', '{"full_name":"Demo Mechanic"}'),
  ('c2000000-0000-4000-8000-0000000000a5', 'dm-s@example.invalid',  '{"full_name":"Sam Stranger"}'),
  ('c3000000-0000-4000-8000-0000000000a1', 'dm-rm@example.invalid', '{"full_name":"Rakesh Real"}');

insert into public.profiles (id, full_name, phone) values
  ('b0000000-0000-4000-8000-000000000001', 'Bot One', '+91 90000 77001'),
  ('b0000000-0000-4000-8000-000000000002', 'Bot Two', '+91 90000 77002');

update public.profiles set roles = array['client','admin']::public.role_t[]
 where id in ('c1000000-0000-4000-8000-0000000000e1', 'c1000000-0000-4000-8000-0000000000ad');
update public.profiles set roles = array['client','mechanic']::public.role_t[], active_role = 'mechanic'
 where id = 'c1000000-0000-4000-8000-0000000000d1';
update public.profiles set emergency_contact_name = 'Meera', emergency_contact_phone = '+91 90000 00200'
 where id = 'c1000000-0000-4000-8000-0000000000c1';

-- B1 is 0.6 km from Baner Road, B2 about 3 km; RM is a real mechanic near Baner.
insert into public.mechanic_profiles
  (user_id, workshop_name, area, specialities, verification, is_online, lat, lng,
   rating_avg, jobs_count, offers_fuel_delivery, is_simulated)
values
  ('b0000000-0000-4000-8000-000000000001', 'Bot Garage One', 'Baner',
     array['flat_tyre','dead_battery','engine_trouble','towing','warning_light'],
     'approved', true, 18.5640, 73.7868, 4.7, 60, true,  true),
  ('b0000000-0000-4000-8000-000000000002', 'Bot Garage Two', 'Aundh',
     array['flat_tyre','towing'],
     'approved', true, 18.5860, 73.8100, 4.4, 30, false, true),
  ('c3000000-0000-4000-8000-0000000000a1', 'Real Rakesh Garage', 'Baner',
     array['flat_tyre','towing'],
     'approved', true, 18.5600, 73.7880, 4.9, 120, false, false),
  ('c1000000-0000-4000-8000-0000000000d1', 'Demo Mechanic Garage', 'Baner',
     array['flat_tyre','towing'],
     'approved', false, 18.5595, 73.7870, 4.8, 20, false, false);

-- The accounts the Director may wipe. (demo_seed.sql does this on a real project.)
insert into public.demo_registry (user_id, who, base_rating, base_jobs) values
  ('c1000000-0000-4000-8000-0000000000c1', 'client',    null, null),
  ('c1000000-0000-4000-8000-0000000000e1', 'presenter', null, null),
  ('c1000000-0000-4000-8000-0000000000ad', 'admin',     null, null),
  ('c1000000-0000-4000-8000-0000000000d1', 'mechanic',  4.8,  20);

-- A stranger with an open request and an emergency event: reset must not touch them.
select set_config('request.jwt.claims',
  json_build_object('sub', 'c2000000-0000-4000-8000-0000000000a5', 'role', 'authenticated')::text, true);
set local role authenticated;
select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
select public.log_emergency_event('ambulance', 18.5590, 73.7868, 'manual');
reset role;

create function pg_temp.act(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true)
$$;

-- Runs one statement as a signed-in user and returns its single value as text.
create function pg_temp.q(u text, qry text) returns text language plpgsql as $$
declare res text;
begin
  perform pg_temp.act(u);
  set local role authenticated;
  execute qry into res;
  reset role;
  return res;
end $$;

-- Everything a reset must bring back, as one value to compare.
create function pg_temp.snap() returns jsonb language sql as $$
  select jsonb_build_object(
    'requests',  (select count(*) from public.service_requests
                   where client_id in (select user_id from public.demo_registry where who <> 'bot')),
    'quotes',    (select count(*) from public.quotes),
    'payments',  (select count(*) from public.payments),
    'reviews',   (select count(*) from public.reviews),
    'messages',  (select count(*) from public.messages),
    'emergency', (select count(*) from public.emergency_events
                   where user_id in (select user_id from public.demo_registry where who <> 'bot')),
    'crash',     (select count(*) from public.crash_events
                   where user_id in (select user_id from public.demo_registry where who <> 'bot')),
    'sms',       (select count(*) from public.sms_outbox
                   where to_user_id in (select user_id from public.demo_registry where who <> 'bot')),
    'mechanics', (select jsonb_agg(jsonb_build_array(user_id, rating_avg, jobs_count, is_online) order by user_id)
                   from public.mechanic_profiles
                  where is_simulated or user_id in (select user_id from public.demo_registry)),
    'fuel',      (select jsonb_agg(jsonb_build_array(fuel_type, price_per_litre, delivery_fee) order by fuel_type)
                   from public.fuel_prices),
    'presenter', (select jsonb_build_object('roles', p.roles, 'active', p.active_role,
                    'mechanic_row', exists (select 1 from public.mechanic_profiles m where m.user_id = p.id))
                   from public.profiles p where p.id = 'c1000000-0000-4000-8000-0000000000e1'),
    'stranger',  jsonb_build_object(
                   'requests',  (select count(*) from public.service_requests
                                  where client_id = 'c2000000-0000-4000-8000-0000000000a5'),
                   'emergency', (select count(*) from public.emergency_events
                                  where user_id = 'c2000000-0000-4000-8000-0000000000a5'))
  )
$$;

-- 1. demo_registry is private ---------------------------------------------------------
do $$
begin
  if not (select relrowsecurity from pg_class where oid = 'public.demo_registry'::regclass) then
    raise exception 'FAIL: row level security is off on demo_registry';
  end if;
  if exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'demo_registry') then
    raise exception 'FAIL: demo_registry must have no policies (nobody reads it through the API)';
  end if;

  set local role anon;
  begin perform count(*) from public.demo_registry; raise exception 'FAIL: anon read demo_registry';
  exception when sqlstate '42501' then null; end;
  reset role;

  perform pg_temp.act('c1000000-0000-4000-8000-0000000000ad');   -- an admin, still not allowed
  set local role authenticated;
  begin perform count(*) from public.demo_registry; raise exception 'FAIL: an admin read demo_registry';
  exception when sqlstate '42501' then null; end;
  begin insert into public.demo_registry (user_id, who) values ('c2000000-0000-4000-8000-0000000000a5', 'client');
    raise exception 'FAIL: an admin wrote demo_registry directly';
  exception when sqlstate '42501' then null; end;
  begin delete from public.demo_registry; raise exception 'FAIL: an admin deleted from demo_registry';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: demo_registry has RLS and no way in through the API';
end $$;

-- 2. demo_seed: admin only, registers the bots, repeatable ------------------------------
do $$
declare res jsonb; n int;
begin
  perform pg_temp.act('c1000000-0000-4000-8000-0000000000c1');
  set local role authenticated;
  begin perform public.demo_seed(); raise exception 'FAIL: a client ran demo_seed';
  exception when insufficient_privilege then null; end;
  reset role;
  set local role anon;
  begin perform public.demo_seed(); raise exception 'FAIL: anon ran demo_seed';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- A bot that went offline comes back online.
  update public.mechanic_profiles set is_online = false where user_id = 'b0000000-0000-4000-8000-000000000002';

  res := pg_temp.q('c1000000-0000-4000-8000-0000000000ad', 'select public.demo_seed()::text')::jsonb;
  if (res ->> 'bots')::int <> 2 then raise exception 'FAIL: demo_seed should report 2 bots, got %', res; end if;

  if (select count(*) from public.demo_registry where who = 'bot') <> 2 then
    raise exception 'FAIL: both simulated mechanics should be registered as bots';
  end if;
  if exists (select 1 from public.demo_registry
              where user_id in ('c3000000-0000-4000-8000-0000000000a1')) then
    raise exception 'FAIL: a real mechanic was registered as a bot';
  end if;
  if (select base_rating from public.demo_registry where user_id = 'b0000000-0000-4000-8000-000000000001') <> 4.7
     or (select base_jobs from public.demo_registry where user_id = 'b0000000-0000-4000-8000-000000000001') <> 60 then
    raise exception 'FAIL: the bot baseline must be the rating and jobs at seed time';
  end if;
  if not (select is_online from public.mechanic_profiles where user_id = 'b0000000-0000-4000-8000-000000000002') then
    raise exception 'FAIL: demo_seed should bring the simulated mechanics online';
  end if;

  -- Run again after the bot drifted: the baseline stays the first one.
  update public.mechanic_profiles set rating_avg = 3.0, jobs_count = 61 where user_id = 'b0000000-0000-4000-8000-000000000001';
  perform pg_temp.q('c1000000-0000-4000-8000-0000000000ad', 'select public.demo_seed()::text');
  select count(*) into n from public.demo_registry where who = 'bot';
  if n <> 2 then raise exception 'FAIL: demo_seed twice must not duplicate bots, got %', n; end if;
  if (select base_rating from public.demo_registry where user_id = 'b0000000-0000-4000-8000-000000000001') <> 4.7 then
    raise exception 'FAIL: a second demo_seed must keep the first baseline';
  end if;
  update public.mechanic_profiles set rating_avg = 4.7, jobs_count = 60 where user_id = 'b0000000-0000-4000-8000-000000000001';
  raise notice 'PASS: demo_seed is admin only, registers bots with a baseline, brings them online and can be run again';
end $$;

-- The state every reset must return to, taken now.
select set_config('t.base', pg_temp.snap()::text, false);

create function pg_temp.demo_quote(u text, rid uuid) returns void language sql as $$
  select pg_temp.q(u, format('select public.demo_bot_act(%L, %L)', rid, 'quote'))
$$;

create function pg_temp.wipe_requests() returns void language sql as $$
  delete from public.service_requests
   where client_id in (select user_id from public.demo_registry where who <> 'bot')
$$;

-- 3. demo_bot_act: the whole chain, and who may ask -------------------------------------
do $$
declare
  c   constant text := 'c1000000-0000-4000-8000-0000000000c1';
  rid uuid; bot uuid; st text; qid uuid; whoami text;
begin
  rid := pg_temp.q(c, $q$select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre',
                            p_lat => 18.5590, p_lng => 73.7868)::text$q$)::uuid;

  -- Not the client, not a mechanic, not an unknown action.
  begin perform pg_temp.q('c2000000-0000-4000-8000-0000000000a5', format('select public.demo_bot_act(%L, %L)', rid, 'accept'));
    raise exception 'FAIL: another client drove the bot';
  exception when insufficient_privilege then null; end;
  begin perform pg_temp.q('c3000000-0000-4000-8000-0000000000a1', format('select public.demo_bot_act(%L, %L)', rid, 'accept'));
    raise exception 'FAIL: a mechanic drove the bot';
  exception when insufficient_privilege then null; end;
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'explode'));
    raise exception 'FAIL: an unknown bot action was accepted';
  exception when invalid_parameter_value then null; end;

  -- Steps out of order are refused and change nothing.
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'en_route'));
    raise exception 'FAIL: the bot went en route before anyone accepted';
  exception when object_not_in_prerequisite_state then null; end;

  -- accept
  -- (called directly, in one session, to see that the caller is still the caller afterwards)
  perform pg_temp.act(c);
  set local role authenticated;
  bot := public.demo_bot_act(rid);                 -- the default action is accept
  whoami := (select auth.uid())::text;
  reset role;
  if whoami <> c then
    raise exception 'FAIL: after demo_bot_act the caller identity was not restored: %', whoami;
  end if;
  if bot <> 'b0000000-0000-4000-8000-000000000001' then
    raise exception 'FAIL: the best simulated mechanic (Bot One) should accept, got %', bot;
  end if;
  select status::text into st from public.service_requests where id = rid;
  if st <> 'accepted' then raise exception 'FAIL: accept should give accepted, got %', st; end if;

  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'arrived'));
    raise exception 'FAIL: the bot skipped en route';
  exception when object_not_in_prerequisite_state then null; end;
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'start'));
    raise exception 'FAIL: the bot started a job it had not reached';
  exception when object_not_in_prerequisite_state then null; end;

  -- en_route runs as the bot; called directly in one session, the caller must be
  -- the caller again afterwards, and when the bot step is refused too.
  perform pg_temp.act(c);
  set local role authenticated;
  perform public.demo_bot_act(rid, 'en_route');
  whoami := (select auth.uid())::text;
  begin perform public.demo_bot_act(rid, 'start'); raise exception 'FAIL: the bot started a job it had not reached';
  exception when object_not_in_prerequisite_state then null; end;
  if whoami <> c or (select auth.uid())::text <> c then
    raise exception 'FAIL: after a bot step (done or refused) the caller identity was not restored: %', (select auth.uid());
  end if;
  reset role;
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'arrived'));
  select status::text into st from public.service_requests where id = rid;
  if st <> 'arrived' then raise exception 'FAIL: expected arrived, got %', st; end if;

  -- start: the bot reads the client's code on the server; nobody types it.
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'quote'));
    raise exception 'FAIL: the bot quoted before the job started';
  exception when object_not_in_prerequisite_state then null; end;
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'start'));
  select status::text into st from public.service_requests where id = rid;
  if st <> 'in_service' then raise exception 'FAIL: expected in_service, got %', st; end if;
  if (select started_at from public.service_requests where id = rid) is null then
    raise exception 'FAIL: start must set started_at';
  end if;

  -- quote: default lines, then the client accepts it; complete is refused until then.
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'quote'));
  select id into qid from public.quotes where request_id = rid;
  if (select status::text from public.quotes where id = qid) <> 'proposed' or (select total from public.quotes where id = qid) <= 0 then
    raise exception 'FAIL: the bot should leave a proposed quote with a total';
  end if;
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'complete'));
    raise exception 'FAIL: the bot completed before the client accepted the quote';
  exception when object_not_in_prerequisite_state then null; end;

  -- A custom quote replaces the unanswered one.
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L, %L::jsonb)', rid, 'quote',
    '{"items":[{"label":"Tyre swap","qty":1,"price":300},{"label":"Valve","qty":2,"price":50}]}'));
  if (select total from public.quotes where id = qid) <> 400 or (select count(*) from public.quotes where request_id = rid) <> 1 then
    raise exception 'FAIL: a custom quote should replace the proposed one and total 400';
  end if;

  perform pg_temp.q(c, format('select public.respond_quote(%L, true)', qid));
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'complete'));
  select status::text into st from public.service_requests where id = rid;
  if st <> 'completed' then raise exception 'FAIL: expected completed, got %', st; end if;

  -- Nothing more can be done to a finished job.
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'en_route'));
    raise exception 'FAIL: the bot acted on a completed job';
  exception when object_not_in_prerequisite_state then null; end;
  perform pg_temp.wipe_requests();
  raise notice 'PASS: demo_bot_act walks accept, en route, arrived, start, quote, complete in order, only for the client, and restores the caller';
end $$;

-- 3b. A real mechanic's job and a stranger's job are not the bot's to touch -------------
do $$
declare
  c   constant text := 'c1000000-0000-4000-8000-0000000000c1';
  rid uuid;
begin
  perform pg_temp.wipe_requests();
  rid := pg_temp.q(c, $q$select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre',
                            p_lat => 18.5590, p_lng => 73.7868)::text$q$)::uuid;
  -- A real mechanic accepts it.
  perform pg_temp.q('c3000000-0000-4000-8000-0000000000a1', format('select public.accept_request(%L)', rid));
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'en_route'));
    raise exception 'FAIL: the bot moved a real mechanic''s job';
  exception when insufficient_privilege then null; end;
  if (select status::text from public.service_requests where id = rid) <> 'accepted' then
    raise exception 'FAIL: a refused bot action must change nothing';
  end if;
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'accept'));
    raise exception 'FAIL: the bot accepted a request a real mechanic already holds';
  exception when object_not_in_prerequisite_state then null; end;

  -- The stranger's own request: the demo client cannot drive a bot on it.
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', (select id from public.service_requests
          where client_id = 'c2000000-0000-4000-8000-0000000000a5'), 'accept'));
    raise exception 'FAIL: the demo client drove the bot on a stranger''s request';
  exception when insufficient_privilege then null; end;

  -- With the only simulated candidates gone the accept is refused too.
  perform pg_temp.wipe_requests();
  rid := pg_temp.q(c, $q$select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre',
                            p_lat => 18.5590, p_lng => 73.7868)::text$q$)::uuid;
  update public.mechanic_profiles set is_simulated = false where user_id in
    ('b0000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000002');
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'accept'));
    raise exception 'FAIL: the bot accepted for a mechanic that is not simulated';
  exception when object_not_in_prerequisite_state then null; end;
  update public.mechanic_profiles set is_simulated = true where user_id in
    ('b0000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000002');
  perform pg_temp.wipe_requests();
  raise notice 'PASS: demo_bot_act refuses a non-simulated mechanic, another client and a job a real mechanic holds';
end $$;

-- 4. The same chain for a fuel order: no quote, fixed price ------------------------------
do $$
declare
  c   constant text := 'c1000000-0000-4000-8000-0000000000c1';
  rid uuid;
begin
  rid := pg_temp.q(c, $q$select public.create_fuel_request('petrol', 5, 18.5590, 73.7868)::text$q$)::uuid;
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'accept'));
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'en_route'));
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'arrived'));
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'start'));
  begin perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'quote'));
    raise exception 'FAIL: the bot quoted a fuel order, which has a fixed price';
  exception when object_not_in_prerequisite_state then null; end;
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'complete'));
  if (select status::text from public.service_requests where id = rid) <> 'completed' then
    raise exception 'FAIL: the fuel order should be completed';
  end if;
  if (select total from public.quotes where request_id = rid) <> 572.50 then
    raise exception 'FAIL: 5 L petrol at 104.50 plus the 50 fee is 572.50, got %', (select total from public.quotes where request_id = rid);
  end if;
  perform pg_temp.wipe_requests();
  raise notice 'PASS: a fuel order goes through the bot with no quote and the posted price';
end $$;

-- 5. demo_reset ----------------------------------------------------------------------------
do $$
declare
  c   constant text := 'c1000000-0000-4000-8000-0000000000c1';
  p   constant text := 'c1000000-0000-4000-8000-0000000000e1';
  ad  constant text := 'c1000000-0000-4000-8000-0000000000ad';
  rid uuid; qid uuid; t0 timestamptz; secs numeric; res jsonb; t text;
begin
  -- A busy demo: a finished and paid job with a review, a crash, an SMS, a changed
  -- fuel rate, and a presenter who has become a mechanic.
  rid := pg_temp.q(c, $q$select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre',
                            p_lat => 18.5590, p_lng => 73.7868)::text$q$)::uuid;
  foreach t in array array['accept','en_route','arrived','start'] loop
    perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, t));
  end loop;
  perform pg_temp.q(c, format('select public.send_message(%L, %L)', rid, 'Where are you?'));
  perform pg_temp.demo_quote(c, rid);
  qid := (select id from public.quotes where request_id = rid);
  perform pg_temp.q(c, format('select public.respond_quote(%L, true)', qid));
  perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'complete'));
  perform pg_temp.q(c, format('select public.pay_request(%L, %L, %L)', rid, 'upi', 'ATG-000001-0001'));
  perform pg_temp.q(c, format('select public.submit_review(%L, 1, %L)', rid, 'Late'));
  perform pg_temp.q(c, $q$select public.log_emergency_event('crash', 18.5590, 73.7868, 'crash_detect')::text$q$);
  perform pg_temp.q(c, $q$select public.log_crash_event(6.1, true, 'sos_sent')::text$q$);
  perform pg_temp.q(c, $q$insert into public.sms_outbox (to_user_id, to_phone, body, kind)
                           values ('c1000000-0000-4000-8000-0000000000c1', '+91 90000 00200', 'Crash', 'alert') returning 'x'$q$);
  perform pg_temp.q(ad, $q$select public.admin_set_fuel_price('petrol', 130, 90)::text$q$);
  perform pg_temp.q(p, $q$select public.submit_mechanic_application('Presenter Garage', 'Baner', 'Baner', 3,
     array['flat_tyre'], array['car']::public.vehicle_kind_t[], 5, false)::text$q$);

  if (select rating_avg from public.mechanic_profiles where user_id = 'b0000000-0000-4000-8000-000000000001') = 4.7 then
    raise exception 'FAIL: the setup should have moved the bot''s rating';
  end if;

  -- Only an admin may reset.
  begin perform pg_temp.q(c, 'select public.demo_reset()::text'); raise exception 'FAIL: a client ran demo_reset';
  exception when insufficient_privilege then null; end;
  perform pg_temp.act(c);
  set local role anon;
  begin perform public.demo_reset(); raise exception 'FAIL: anon ran demo_reset';
  exception when sqlstate '42501' then null; end;
  reset role;
  if (pg_temp.snap() ->> 'requests')::int = 0 then raise exception 'FAIL: a refused reset must change nothing'; end if;

  t0 := clock_timestamp();
  res := pg_temp.q(ad, 'select public.demo_reset()::text')::jsonb;
  secs := extract(epoch from clock_timestamp() - t0);
  if secs >= 10 then raise exception 'FAIL: reset took % s, the limit is 10 s', secs; end if;

  if pg_temp.snap() is distinct from current_setting('t.base')::jsonb then
    raise exception E'FAIL: reset did not return the demo to its baseline.\nnow:  %\nbase: %',
      pg_temp.snap(), current_setting('t.base');
  end if;
  if (res ->> 'requests')::int < 1 then raise exception 'FAIL: reset should report what it removed, got %', res; end if;
  raise notice 'PASS: demo_reset is admin only, clears the demo accounts, restores bots, fuel rates and the presenter, in % s', round(secs, 3);
end $$;

-- 5b. Reset leaves everybody else alone and keeps the registry --------------------------------
do $$
begin
  if (select count(*) from public.service_requests where client_id = 'c2000000-0000-4000-8000-0000000000a5') <> 1
     or (select count(*) from public.emergency_events where user_id = 'c2000000-0000-4000-8000-0000000000a5') <> 1 then
    raise exception 'FAIL: reset removed a stranger''s request or emergency event';
  end if;
  if (select count(*) from public.demo_registry) <> 6 then
    raise exception 'FAIL: reset must keep the registry, got % rows', (select count(*) from public.demo_registry);
  end if;
  if not exists (select 1 from public.profiles where id = 'c1000000-0000-4000-8000-0000000000c1') then
    raise exception 'FAIL: reset must not delete the demo accounts themselves';
  end if;
  raise notice 'PASS: reset leaves strangers, the registry and the accounts alone';
end $$;

-- 6. Five scenes, each twice in a row ------------------------------------------------------
-- Every scene ends with a reset and then compares the database with the baseline.
create function pg_temp.reset_and_check(label text) returns void language plpgsql as $$
begin
  perform pg_temp.q('c1000000-0000-4000-8000-0000000000ad', 'select public.demo_reset()::text');
  if pg_temp.snap() is distinct from current_setting('t.base')::jsonb then
    raise exception E'FAIL: % left the demo different from its baseline.\nnow:  %\nbase: %',
      label, pg_temp.snap(), current_setting('t.base');
  end if;
end $$;

-- Scene 1: Flat tyre on Baner Road
do $$
declare
  c constant text := 'c1000000-0000-4000-8000-0000000000c1';
  rid uuid; qid uuid; i int; t text; secs numeric; t0 timestamptz;
begin
  for i in 1..2 loop
    rid := pg_temp.q(c, $q$select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre',
              p_lat => 18.5590, p_lng => 73.7868, p_address_text => 'Baner Road, Pune')::text$q$)::uuid;
    if (select count(*) from public.request_candidates where request_id = rid and response = 'pending') < 2 then
      raise exception 'FAIL: scene 1 run %: the request should be offered to the nearby mechanics', i;
    end if;
    foreach t in array array['accept','en_route','arrived','start','quote'] loop
      perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, t));
    end loop;
    qid := (select id from public.quotes where request_id = rid);
    perform pg_temp.q(c, format('select public.respond_quote(%L, true)', qid));
    perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'complete'));
    perform pg_temp.q(c, format('select public.pay_request(%L, %L, %L)', rid, 'upi', 'ATG-000101-000' || i));
    perform pg_temp.q(c, format('select public.submit_review(%L, 5, %L)', rid, 'Quick and polite'));
    if (select status::text from public.service_requests where id = rid) <> 'completed'
       or (select count(*) from public.payments where request_id = rid) <> 1
       or (select count(*) from public.reviews where request_id = rid) <> 1
       or (select jobs_count from public.mechanic_profiles where user_id = 'b0000000-0000-4000-8000-000000000001') <> 61 then
      raise exception 'FAIL: scene 1 run %: the job should be completed, paid and reviewed, the bot at 61 jobs', i;
    end if;
    t0 := clock_timestamp();
    perform pg_temp.reset_and_check('scene 1 run ' || i);
    secs := extract(epoch from clock_timestamp() - t0);
    if secs >= 10 then raise exception 'FAIL: scene 1 reset took % s', secs; end if;
  end loop;
  raise notice 'PASS: scene 1 (flat tyre on Baner Road) ran twice in a row and reset cleanly';
end $$;

-- Scene 2: Nobody accepts (the second run leaves the request open and resets it)
do $$
declare
  p constant text := 'c1000000-0000-4000-8000-0000000000e1';
  rid uuid; i int; lvl jsonb;
begin
  for i in 1..2 loop
    rid := pg_temp.q(p, $q$select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre',
              p_lat => 18.5590, p_lng => 73.7868)::text$q$)::uuid;
    -- Nobody calls the bot. The client widens the search, then waits.
    lvl := pg_temp.q(p, format('select public.escalate_request(%L)::text', rid))::jsonb;
    if (lvl ->> 'level')::int <> 1 or (lvl ->> 'radius_km')::numeric <> 10 then
      raise exception 'FAIL: scene 2 run %: first escalation should be level 1 at 10 km, got %', i, lvl;
    end if;
    lvl := pg_temp.q(p, format('select public.escalate_request(%L)::text', rid))::jsonb;
    if (lvl ->> 'level')::int <> 2 then
      raise exception 'FAIL: scene 2 run %: second escalation should be level 2, got %', i, lvl;
    end if;
    if (select status::text from public.service_requests where id = rid) <> 'searching' then
      raise exception 'FAIL: scene 2 run %: nobody accepted, so it must still be searching', i;
    end if;
    if i = 1 then
      perform pg_temp.q(p, format('select public.cancel_request(%L, %L)', rid, 'Nobody came'));
    end if;
    perform pg_temp.reset_and_check('scene 2 run ' || i);
  end loop;
  raise notice 'PASS: scene 2 (nobody accepts) ran twice in a row, once cancelled and once left open, and reset cleanly';
end $$;

-- Scene 3: Crash on the road
do $$
declare
  c constant text := 'c1000000-0000-4000-8000-0000000000c1';
  rid uuid; qid uuid; i int; t text;
begin
  for i in 1..2 loop
    perform pg_temp.q(c, $q$select public.log_emergency_event('crash', 18.5590, 73.7868, 'crash_detect')::text$q$);
    rid := pg_temp.q(c, $q$select public.create_request(p_kind => 'sos', p_problem => 'accident',
              p_lat => 18.5590, p_lng => 73.7868, p_triage => '{"source":"crash_detect"}')::text$q$)::uuid;
    perform pg_temp.q(c, format('select public.log_crash_event(6.4, true, %L, %L)', 'sos_sent', rid));
    perform pg_temp.q(c, $q$insert into public.sms_outbox (to_user_id, to_phone, body, kind)
        values ('c1000000-0000-4000-8000-0000000000c1', '+91 90000 00200', 'Crash detected', 'alert') returning 'x'$q$);
    foreach t in array array['accept','en_route','arrived','start','quote'] loop
      perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, t));
    end loop;
    qid := (select id from public.quotes where request_id = rid);
    perform pg_temp.q(c, format('select public.respond_quote(%L, true)', qid));
    perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, 'complete'));
    if (select count(*) from public.crash_events where user_id = c::uuid) <> 1
       or (select count(*) from public.emergency_events where user_id = c::uuid and source = 'crash_detect') <> 1
       or (select count(*) from public.sms_outbox where to_user_id = c::uuid) <> 1 then
      raise exception 'FAIL: scene 3 run %: one crash event, one emergency event and one SMS expected', i;
    end if;
    perform pg_temp.reset_and_check('scene 3 run ' || i);
  end loop;
  raise notice 'PASS: scene 3 (crash on the road) ran twice in a row and reset cleanly';
end $$;

-- Scene 4: Out of fuel (the admin changes the rate, reset puts it back)
do $$
declare
  c  constant text := 'c1000000-0000-4000-8000-0000000000c1';
  ad constant text := 'c1000000-0000-4000-8000-0000000000ad';
  rid uuid; i int; t text;
begin
  for i in 1..2 loop
    perform pg_temp.q(ad, $q$select public.admin_set_fuel_price('petrol', 111.00, 40)::text$q$);
    rid := pg_temp.q(c, $q$select public.create_fuel_request('petrol', 2, 18.5590, 73.7868)::text$q$)::uuid;
    foreach t in array array['accept','en_route','arrived','start','complete'] loop
      perform pg_temp.q(c, format('select public.demo_bot_act(%L, %L)', rid, t));
    end loop;
    if (select total from public.quotes where request_id = rid) <> 262.00 then
      raise exception 'FAIL: scene 4 run %: 2 L at 111.00 plus 40 is 262.00, got %', i, (select total from public.quotes where request_id = rid);
    end if;
    perform pg_temp.q(c, format('select public.pay_request(%L, %L, %L)', rid, 'cash', 'ATG-000401-000' || i));
    perform pg_temp.reset_and_check('scene 4 run ' || i);
    if (select price_per_litre from public.fuel_prices where fuel_type = 'petrol') <> 104.50 then
      raise exception 'FAIL: scene 4 run %: reset must restore the petrol rate', i;
    end if;
  end loop;
  raise notice 'PASS: scene 4 (out of fuel) ran twice in a row; reset restores the posted rate';
end $$;

-- Scene 5: Mechanic onboarding (the presenter applies, an admin approves, they go online)
do $$
declare
  p  constant text := 'c1000000-0000-4000-8000-0000000000e1';
  ad constant text := 'c1000000-0000-4000-8000-0000000000ad';
  i int; d text; did uuid;
begin
  for i in 1..2 loop
    perform pg_temp.q(p, $q$select public.submit_mechanic_application('Presenter Garage', 'Baner Road', 'Baner', 4,
       array['flat_tyre','towing'], array['car','suv']::public.vehicle_kind_t[], 6, false)::text$q$);
    foreach d in array array['govt_id','trade_cert','selfie'] loop
      perform pg_temp.q(p, format('select public.submit_mechanic_document(%L, %L)', d, p || '/' || d || '.jpg'));
    end loop;
    if (select verification::text from public.mechanic_profiles where user_id = p::uuid) <> 'pending' then
      raise exception 'FAIL: scene 5 run %: a new application is pending', i;
    end if;
    for did in select id from public.mechanic_documents where mechanic_id = p::uuid loop
      perform pg_temp.q(ad, format('select public.admin_review_document(%L, %L)', did, 'approved'));
    end loop;
    perform pg_temp.q(ad, format('select public.admin_set_verification(%L, %L)', p, 'approved'));
    perform pg_temp.q(p, $q$select public.set_mechanic_online(true, 18.5595, 73.7870)::text$q$);
    if not (select is_online from public.mechanic_profiles where user_id = p::uuid)
       or not exists (select 1 from public.profiles pr where pr.id = p::uuid and 'mechanic'::public.role_t = any (pr.roles))
       or (select count(*) from public.mechanic_documents where mechanic_id = p::uuid) <> 3 then
      raise exception 'FAIL: scene 5 run %: the presenter should be an approved, online mechanic with three documents', i;
    end if;
    perform pg_temp.reset_and_check('scene 5 run ' || i);
    if exists (select 1 from public.mechanic_documents where mechanic_id = p::uuid) then
      raise exception 'FAIL: scene 5 run %: reset must remove the presenter''s documents', i;
    end if;
  end loop;
  raise notice 'PASS: scene 5 (mechanic onboarding) ran twice in a row and reset cleanly';
end $$;

-- 7. All five once more, back to back, without looking in between -----------------------------
do $$
declare
  c  constant text := 'c1000000-0000-4000-8000-0000000000c1';
  p  constant text := 'c1000000-0000-4000-8000-0000000000e1';
  rid uuid; t text;
begin
  -- A request left open by the previous scene must not block the next one.
  rid := pg_temp.q(p, $q$select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre',
            p_lat => 18.5590, p_lng => 73.7868)::text$q$)::uuid;
  rid := pg_temp.q(c, $q$select public.create_fuel_request('diesel', 10, 18.5590, 73.7868)::text$q$)::uuid;
  perform pg_temp.reset_and_check('the final reset');
  rid := pg_temp.q(c, $q$select public.create_request(p_kind => 'sos', p_problem => 'flat_tyre',
            p_lat => 18.5590, p_lng => 73.7868)::text$q$)::uuid;
  perform pg_temp.q(c, format('select public.demo_bot_act(%L)', rid));
  perform pg_temp.reset_and_check('the last accept');
  raise notice 'PASS: open requests and half-finished jobs are cleared, so the next scene always starts clean';
end $$;

do $$ begin raise notice 'ALL PASSED: 0013_demo'; end $$;

rollback;
