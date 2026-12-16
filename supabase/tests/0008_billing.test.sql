-- 0008_billing.test.sql  (Phase 4)
-- Written before the migration. Proves the money side: quotes (built by the
-- assigned mechanic, answered by the client, totalled by the server), the rule
-- that a job cannot complete over an unanswered quote, a payment that cannot be
-- duplicated, reviews that move the rating, who can read what, the history
-- list and the mechanic's earnings for today.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0008 applied.
--   A = client, B = another client, M1 = the mechanic who gets the job (rating
--   4.0 over 10 jobs), M2 = another approved mechanic, AD = an admin.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'bill-a@example.invalid',  '{"full_name":"Aarav Kulkarni","phone":"+91 90000 11111"}'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'bill-b@example.invalid',  '{"full_name":"Bela Client"}'),
  ('11111111-0000-0000-0000-000000000001', 'bill-m1@example.invalid', '{"full_name":"Rahul Patil"}'),
  ('22222222-0000-0000-0000-000000000002', 'bill-m2@example.invalid', '{"full_name":"Imran S."}'),
  ('99999999-0000-0000-0000-000000000009', 'bill-ad@example.invalid', '{"full_name":"Admin Anya"}');

update public.profiles set roles = array['client','admin']::public.role_t[]
 where id = '99999999-0000-0000-0000-000000000009';

insert into public.mechanic_profiles
  (user_id, workshop_name, area, specialities, verification, is_online, lat, lng, rating_avg, jobs_count)
values
  ('11111111-0000-0000-0000-000000000001', 'Shivaji Nagar Garage', 'Baner', array['flat_tyre'], 'approved', true, 18.5680, 73.7868, 4.0, 10),
  ('22222222-0000-0000-0000-000000000002', 'Imran Tyres',          'Baner', array['flat_tyre'], 'approved', true, 18.5600, 73.7900, 4.7, 20);

insert into public.vehicles (owner_id, kind, make, model, fuel, reg_number) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'car', 'Maruti', 'Swift', 'petrol', 'MH12 AB 4521');

create function pg_temp.act(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true)
$$;

-- A request taken all the way to in_service (the start code entered).
create function pg_temp.working(keep boolean default false) returns uuid language plpgsql as $$
declare rid uuid; code text;
begin
  if not keep then delete from public.service_requests; end if;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868,
    p_vehicle_id => (select id from public.vehicles limit 1), p_address_text => 'Baner, Pune');
  reset role;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.accept_request(rid);
  perform public.set_request_status(rid, 'en_route');
  perform public.set_request_status(rid, 'arrived');
  reset role;
  select s.code into code from public.request_start_codes s where s.request_id = rid;
  set local role authenticated;
  perform public.verify_start_otp(rid, code);
  reset role;
  return rid;
end $$;

create function pg_temp.items() returns jsonb language sql as $$
  select '[{"label":"Tube repair","qty":1,"price":200},{"label":"Visiting charge","qty":2,"price":75.50}]'::jsonb
$$;

-- A job with an accepted quote of 351.00, completed and ready to pay.
create function pg_temp.completed(keep boolean default false) returns uuid language plpgsql as $$
declare rid uuid := pg_temp.working(keep); qid uuid;
begin
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  qid := public.propose_quote(rid, pg_temp.items());
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.respond_quote(qid, true);
  reset role;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.set_request_status(rid, 'completed');
  reset role;
  return rid;
end $$;

-- 1. propose_quote: the server totals the lines ---------------------------------
do $$
declare rid uuid := pg_temp.working(); qid uuid; qid2 uuid; q public.quotes; n int;
begin
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  qid := public.propose_quote(rid, pg_temp.items());
  reset role;
  select * into q from public.quotes where id = qid;
  if q.total <> 351.00 then raise exception 'FAIL: 200 + 2 x 75.50 should total 351.00, got %', q.total; end if;
  if q.status <> 'proposed' or q.request_id <> rid or q.mechanic_id <> '11111111-0000-0000-0000-000000000001' then
    raise exception 'FAIL: a new quote is proposed, for this request and mechanic: %', row_to_json(q);
  end if;
  if jsonb_array_length(q.items) <> 2 then raise exception 'FAIL: both lines should be kept'; end if;

  -- Revising a quote the client has not answered edits it in place.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  qid2 := public.propose_quote(rid, '[{"label":"Tube repair","qty":1,"price":250}]');
  reset role;
  if qid2 <> qid then raise exception 'FAIL: revising an unanswered quote should keep one row'; end if;
  select count(*) into n from public.quotes where request_id = rid;
  if n <> 1 then raise exception 'FAIL: expected one quote row, found %', n; end if;
  if (select total from public.quotes where id = qid) <> 250 then raise exception 'FAIL: the revised total should be 250'; end if;
  raise notice 'PASS: the server totals the quote lines, and revising an unanswered quote keeps one row';
end $$;

-- 2. propose_quote: input and who -------------------------------------------------
do $$
declare rid uuid := pg_temp.working();
  bad text[] := array[
    '[]',
    '{"label":"x","qty":1,"price":1}',
    '[{"label":"","qty":1,"price":10}]',
    '[{"label":"Tube","qty":0,"price":10}]',
    '[{"label":"Tube","qty":100,"price":10}]',
    '[{"label":"Tube","qty":1,"price":-5}]',
    '[{"label":"Tube","qty":1,"price":0}]',
    '[{"label":"Tube","qty":1,"price":300000}]',
    '[{"label":"Tube","qty":1}]'];
  b text; i int;
begin
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  foreach b in array bad loop
    begin perform public.propose_quote(rid, b::jsonb);
      raise exception 'FAIL: a bad quote was accepted: %', b;
    exception when sqlstate '22023' then null; end;
  end loop;
  begin perform public.propose_quote(rid, (select jsonb_agg(jsonb_build_object('label', 'Item ' || g, 'qty', 1, 'price', 10)) from generate_series(1, 11) g));
    raise exception 'FAIL: an 11 line quote was accepted';
  exception when sqlstate '22023' then null; end;
  reset role;

  -- The client, another mechanic and another client cannot propose.
  foreach b in array array['aaaaaaaa-0000-0000-0000-00000000000a', '22222222-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-00000000000b'] loop
    perform pg_temp.act(b);
    set local role authenticated;
    begin perform public.propose_quote(rid, pg_temp.items());
      raise exception 'FAIL: % proposed a quote on a job that is not theirs', b;
    exception when sqlstate '42501' then null; end;
    reset role;
  end loop;
  raise notice 'PASS: quote lines are validated and only the assigned mechanic proposes';
end $$;

-- 3. propose_quote: only while working -------------------------------------------
do $$
declare rid uuid; code text;
begin
  -- Arrived but not started.
  delete from public.service_requests;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  reset role;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.accept_request(rid);
  begin perform public.propose_quote(rid, pg_temp.items());
    raise exception 'FAIL: a quote was proposed before the job started';
  exception when sqlstate '55000' then null; end;
  reset role;
  raise notice 'PASS: a quote needs a started job';
end $$;

-- 4. respond_quote ------------------------------------------------------------------
do $$
declare rid uuid := pg_temp.working(); qid uuid; qid2 uuid; st public.quote_status_t;
begin
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  qid := public.propose_quote(rid, pg_temp.items());
  begin perform public.respond_quote(qid, true);
    raise exception 'FAIL: the mechanic accepted their own quote';
  exception when sqlstate '42501' then null; end;
  reset role;
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  begin perform public.respond_quote(qid, true);
    raise exception 'FAIL: a stranger answered a quote';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- The client rejects; the mechanic proposes a new one; the client accepts it.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.respond_quote(qid, false);
  reset role;
  select status into st from public.quotes where id = qid;
  if st <> 'rejected' then raise exception 'FAIL: the quote should be rejected, is %', st; end if;
  if (select responded_at from public.quotes where id = qid) is null then raise exception 'FAIL: responded_at should be set'; end if;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.respond_quote(qid, true);
    raise exception 'FAIL: a rejected quote was accepted afterwards';
  exception when sqlstate '55000' then null; end;
  reset role;

  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  qid2 := public.propose_quote(rid, '[{"label":"Tube repair","qty":1,"price":180}]');
  reset role;
  if qid2 = qid then raise exception 'FAIL: after a rejection the new quote is a new row'; end if;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.respond_quote(qid2, true);
  reset role;
  if (select status from public.quotes where id = qid2) <> 'accepted' then raise exception 'FAIL: the second quote should be accepted'; end if;

  -- An accepted price is settled: no revisions, no second answer.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.propose_quote(rid, pg_temp.items());
    raise exception 'FAIL: an accepted quote was changed';
  exception when sqlstate '55000' then null; end;
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.respond_quote(qid2, false);
    raise exception 'FAIL: an accepted quote was rejected afterwards';
  exception when sqlstate '55000' then null; end;
  reset role;
  raise notice 'PASS: only the client answers a quote, once; a rejection allows a new quote; an accepted price is final';
end $$;

-- 5. completed needs an answered quote ---------------------------------------------
do $$
declare rid uuid; qid uuid;
begin
  -- No quote at all: the job may complete (nothing to bill).
  rid := pg_temp.working();
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.set_request_status(rid, 'completed');
  reset role;
  if (select status from public.service_requests where id = rid) <> 'completed' then
    raise exception 'FAIL: a job without a quote should be able to complete';
  end if;

  -- A proposed quote the client has not answered blocks completion.
  rid := pg_temp.working();
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  qid := public.propose_quote(rid, pg_temp.items());
  begin perform public.set_request_status(rid, 'completed');
    raise exception 'FAIL: the job completed over an unanswered quote';
  exception when sqlstate '55000' then null; end;
  reset role;

  -- A rejected quote blocks it too.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.respond_quote(qid, false);
  reset role;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.set_request_status(rid, 'completed');
    raise exception 'FAIL: the job completed over a rejected quote';
  exception when sqlstate '55000' then null; end;
  reset role;

  -- An accepted one lets it through.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  qid := public.propose_quote(rid, pg_temp.items());
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.respond_quote(qid, true);
  reset role;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.set_request_status(rid, 'completed');
  reset role;
  if (select completed_at from public.service_requests where id = rid) is null then raise exception 'FAIL: completed_at should be set'; end if;

  -- The earlier rules still hold.
  rid := pg_temp.working();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.set_request_status(rid, 'completed');
    raise exception 'FAIL: the client completed the job';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: completing needs an accepted quote whenever a quote exists';
end $$;

-- 6. pay_request ----------------------------------------------------------------------
do $$
declare rid uuid := pg_temp.completed(); pid uuid; p public.payments; rid2 uuid; n int;
begin
  -- Not the mechanic, not a stranger.
  foreach pid in array array['11111111-0000-0000-0000-000000000001'::uuid, 'bbbbbbbb-0000-0000-0000-00000000000b'::uuid] loop
    perform pg_temp.act(pid::text);
    set local role authenticated;
    begin perform public.pay_request(rid, 'upi', 'ATG-261216-1001');
      raise exception 'FAIL: % paid someone else''s job', pid;
    exception when sqlstate '42501' then null; end;
    reset role;
  end loop;

  -- Bad receipt and method input.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.pay_request(rid, 'upi', 'hello');
    raise exception 'FAIL: a malformed receipt number was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.pay_request(rid, 'upi', null);
    raise exception 'FAIL: a missing receipt number was accepted';
  exception when sqlstate '22023' then null; end;

  pid := public.pay_request(rid, 'upi', 'ATG-261216-1001');
  reset role;
  select * into p from public.payments where id = pid;
  if p.amount <> 351.00 then raise exception 'FAIL: the amount comes from the accepted quote (351.00), got %', p.amount; end if;
  if p.payer_id <> 'aaaaaaaa-0000-0000-0000-00000000000a' or p.method <> 'upi' or p.receipt_no <> 'ATG-261216-1001' or p.status <> 'paid' then
    raise exception 'FAIL: payment row is wrong: %', row_to_json(p);
  end if;
  if p.paid_at is null then raise exception 'FAIL: paid_at should be set'; end if;

  -- A second payment for the same job is refused.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.pay_request(rid, 'card', 'ATG-261216-2002');
    raise exception 'FAIL: the same job was paid twice';
  exception when sqlstate '55000' then null; end;
  reset role;
  select count(*) into n from public.payments where request_id = rid;
  if n <> 1 then raise exception 'FAIL: expected one payment, found %', n; end if;

  -- The same receipt number on another job is refused cleanly.
  rid2 := pg_temp.completed(true);
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.pay_request(rid2, 'cash', 'ATG-261216-1001');
    raise exception 'FAIL: a receipt number was reused';
  exception when sqlstate '55000' then null; end;
  perform public.pay_request(rid2, 'cash', 'ATG-261216-3003');
  reset role;
  raise notice 'PASS: only the client pays, the amount is the accepted quote, and a job is paid once';
end $$;

-- 7. pay_request: only a completed job with a quote ---------------------------------------
do $$
declare rid uuid; qid uuid;
begin
  -- In service: not payable yet.
  rid := pg_temp.working();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.pay_request(rid, 'upi', 'ATG-261216-4004');
    raise exception 'FAIL: a job in service was paid';
  exception when sqlstate '55000' then null; end;
  reset role;

  -- Completed with no quote: nothing to pay.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  perform public.set_request_status(rid, 'completed');
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.pay_request(rid, 'upi', 'ATG-261216-4004');
    raise exception 'FAIL: a job with no quote was paid';
  exception when sqlstate '55000' then null; end;
  reset role;
  raise notice 'PASS: payment needs a completed job and an accepted quote';
end $$;

-- 8. Quotes, payments and reviews: who reads, and nobody writes directly ----------------
do $$
declare rid uuid := pg_temp.completed(); n int; pid uuid;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  pid := public.pay_request(rid, 'upi', 'ATG-261216-5005');
  perform public.submit_review(rid, 5, 'Quick and polite');
  reset role;

  -- Both parties read all three; the admin too.
  foreach pid in array array['aaaaaaaa-0000-0000-0000-00000000000a'::uuid, '11111111-0000-0000-0000-000000000001'::uuid, '99999999-0000-0000-0000-000000000009'::uuid] loop
    perform pg_temp.act(pid::text);
    set local role authenticated;
    select (select count(*) from public.quotes) + (select count(*) from public.payments) + (select count(*) from public.reviews) into n;
    reset role;
    if n <> 3 then raise exception 'FAIL: % should read 3 rows (quote, payment, review), reads %', pid, n; end if;
  end loop;

  -- Strangers read nothing.
  foreach pid in array array['bbbbbbbb-0000-0000-0000-00000000000b'::uuid, '22222222-0000-0000-0000-000000000002'::uuid] loop
    perform pg_temp.act(pid::text);
    set local role authenticated;
    select (select count(*) from public.quotes) + (select count(*) from public.payments) + (select count(*) from public.reviews) into n;
    reset role;
    if n <> 0 then raise exception 'FAIL: a stranger (%) reads % billing rows', pid, n; end if;
  end loop;

  set local role anon;
  begin perform 1 from public.quotes; raise exception 'FAIL: anon reads quotes';
  exception when insufficient_privilege then null; end;
  begin perform 1 from public.payments; raise exception 'FAIL: anon reads payments';
  exception when insufficient_privilege then null; end;
  begin perform 1 from public.reviews; raise exception 'FAIL: anon reads reviews';
  exception when insufficient_privilege then null; end;
  reset role;

  -- No direct writes, by either party.
  foreach pid in array array['aaaaaaaa-0000-0000-0000-00000000000a'::uuid, '11111111-0000-0000-0000-000000000001'::uuid] loop
    perform pg_temp.act(pid::text);
    set local role authenticated;
    begin update public.quotes set total = 1; raise exception 'FAIL: % edited a quote', pid;
    exception when insufficient_privilege then null; end;
    begin update public.payments set amount = 1; raise exception 'FAIL: % edited a payment', pid;
    exception when insufficient_privilege then null; end;
    begin delete from public.payments; raise exception 'FAIL: % deleted a payment', pid;
    exception when insufficient_privilege then null; end;
    begin update public.reviews set rating = 1; raise exception 'FAIL: % edited a review', pid;
    exception when insufficient_privilege then null; end;
    begin insert into public.quotes (request_id, mechanic_id, items, total) select request_id, mechanic_id, items, 1 from public.quotes limit 1;
      raise exception 'FAIL: % inserted a quote', pid;
    exception when insufficient_privilege then null; end;
    reset role;
  end loop;
  raise notice 'PASS: only the parties (and an admin) read billing rows, and nobody writes them directly';
end $$;

-- 9. submit_review: rating and counts -------------------------------------------------------
do $$
declare rid uuid; m public.mechanic_profiles; rid_open uuid;
begin
  -- Earlier sections reviewed jobs of this mechanic; start again from 4.0 over 10.
  update public.mechanic_profiles set rating_avg = 4.0, jobs_count = 10
   where user_id = '11111111-0000-0000-0000-000000000001';
  -- Not before the job is done.
  rid_open := pg_temp.working();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.submit_review(rid_open, 5, null);
    raise exception 'FAIL: a job in service was reviewed';
  exception when sqlstate '55000' then null; end;
  reset role;

  rid := pg_temp.completed();
  -- Not the mechanic, not a stranger.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.submit_review(rid, 5, 'I am great');
    raise exception 'FAIL: the mechanic reviewed themselves';
  exception when sqlstate '42501' then null; end;
  reset role;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.submit_review(rid, 0, null);
    raise exception 'FAIL: rating 0 was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.submit_review(rid, 6, null);
    raise exception 'FAIL: rating 6 was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.submit_review(rid, 5, repeat('x', 501));
    raise exception 'FAIL: a 501 character comment was accepted';
  exception when sqlstate '22023' then null; end;
  perform public.submit_review(rid, 5, '  Quick and polite  ');
  reset role;

  select * into m from public.mechanic_profiles where user_id = '11111111-0000-0000-0000-000000000001';
  -- (4.0 x 10 + 5) / 11 = 4.09, kept to one decimal as 4.1
  if m.jobs_count <> 11 then raise exception 'FAIL: jobs_count should be 11, is %', m.jobs_count; end if;
  if m.rating_avg <> 4.1 then raise exception 'FAIL: rating_avg should be 4.1, is %', m.rating_avg; end if;
  if (select comment from public.reviews where request_id = rid) <> 'Quick and polite' then raise exception 'FAIL: the comment should be trimmed'; end if;

  -- One review per job.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.submit_review(rid, 1, 'again');
    raise exception 'FAIL: a job was reviewed twice';
  exception when sqlstate '55000' then null; end;
  reset role;
  select * into m from public.mechanic_profiles where user_id = '11111111-0000-0000-0000-000000000001';
  if m.jobs_count <> 11 then raise exception 'FAIL: a refused second review changed jobs_count'; end if;
  raise notice 'PASS: a review needs a completed job, is the client''s, once, and moves rating_avg and jobs_count';
end $$;

-- 10. job_history -------------------------------------------------------------------------------
do $$
declare rid uuid; h record; n int;
begin
  delete from public.service_requests;
  rid := pg_temp.completed();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.pay_request(rid, 'upi', 'ATG-261216-6006');
  perform public.submit_review(rid, 4, 'Good');
  select * into h from public.job_history('client') limit 1;
  select count(*) into n from public.job_history('client');
  reset role;
  if n <> 1 then raise exception 'FAIL: the client has 1 job in history, sees %', n; end if;
  if h.request_id <> rid or h.status <> 'completed' or h.total <> 351.00 or h.paid is not true
     or h.rating <> 4 or h.other_name <> 'Rahul Patil' or h.other_workshop <> 'Shivaji Nagar Garage'
     or h.vehicle_label <> 'Maruti Swift' or h.receipt_no <> 'ATG-261216-6006' or h.paid_method <> 'upi'
     or h.other_id <> '11111111-0000-0000-0000-000000000001' then
    raise exception 'FAIL: the client history row is wrong: %', row_to_json(h);
  end if;

  -- The mechanic sees the client's name and registration; never the other way round.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  select * into h from public.job_history('mechanic') limit 1;
  select count(*) into n from public.job_history('mechanic');
  reset role;
  if n <> 1 or h.other_name <> 'Aarav Kulkarni' or h.total <> 351.00 or h.paid is not true or h.reg_number <> 'MH12 AB 4521' then
    raise exception 'FAIL: the mechanic history row is wrong: %', row_to_json(h);
  end if;

  -- Wrong side, strangers and bad input.
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  select count(*) into n from public.job_history('client');
  reset role;
  if n <> 0 then raise exception 'FAIL: a mechanic sees % rows as a client', n; end if;
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  select count(*) into n from public.job_history('client');
  begin perform public.job_history('admin');
    raise exception 'FAIL: job_history accepted an unknown side';
  exception when sqlstate '22023' then null; end;
  reset role;
  if n <> 0 then raise exception 'FAIL: a stranger sees % history rows', n; end if;

  -- A job still in progress is not history.
  rid := pg_temp.working();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select count(*) into n from public.job_history('client');
  reset role;
  if n <> 0 then raise exception 'FAIL: an active job appears in history'; end if;

  set local role anon;
  begin perform 1 from public.job_history('client'); raise exception 'FAIL: anon reads job history';
  exception when insufficient_privilege then null; end;
  reset role;
  raise notice 'PASS: history lists finished jobs for each side with the right names, total, payment and rating';
end $$;

-- 11. mechanic_earnings_today ---------------------------------------------------------------------
do $$
declare r1 uuid; r2 uuid; e numeric;
begin
  delete from public.service_requests;
  r1 := pg_temp.completed();
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.pay_request(r1, 'cash', 'ATG-261216-7007');
  reset role;

  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  e := public.mechanic_earnings_today();
  reset role;
  if e <> 351.00 then raise exception 'FAIL: today''s earnings should be 351.00, got %', e; end if;

  -- A payment from yesterday is not today's.
  update public.payments set paid_at = now() - interval '2 days' where request_id = r1;
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  e := public.mechanic_earnings_today();
  reset role;
  if e <> 0 then raise exception 'FAIL: an old payment counted as today''s, got %', e; end if;

  -- Another mechanic earns nothing from this job.
  update public.payments set paid_at = now() where request_id = r1;
  perform pg_temp.act('22222222-0000-0000-0000-000000000002');
  set local role authenticated;
  e := public.mechanic_earnings_today();
  reset role;
  if e <> 0 then raise exception 'FAIL: another mechanic earned %', e; end if;
  raise notice 'PASS: earnings today count this mechanic''s payments made today';
end $$;

-- 12. Access and Realtime ---------------------------------------------------------------------------
do $$
declare n int;
begin
  set local role anon;
  begin perform public.propose_quote('f0000000-0000-0000-0000-000000000001', '[]'); raise exception 'FAIL: anon proposes quotes';
  exception when insufficient_privilege then null; end;
  begin perform public.respond_quote('f0000000-0000-0000-0000-000000000001', true); raise exception 'FAIL: anon answers quotes';
  exception when insufficient_privilege then null; end;
  begin perform public.pay_request('f0000000-0000-0000-0000-000000000001', 'upi', 'ATG-261216-0000'); raise exception 'FAIL: anon pays';
  exception when insufficient_privilege then null; end;
  begin perform public.submit_review('f0000000-0000-0000-0000-000000000001', 5, null); raise exception 'FAIL: anon reviews';
  exception when insufficient_privilege then null; end;
  begin perform public.mechanic_earnings_today(); raise exception 'FAIL: anon reads earnings';
  exception when insufficient_privilege then null; end;
  reset role;

  select count(*) into n from pg_publication_tables
   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename in ('quotes', 'payments');
  if n <> 2 then raise exception 'FAIL: quotes and payments must stream through Realtime, found %', n; end if;
  raise notice 'PASS: anon is locked out of every billing function, and quotes and payments stream through Realtime';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
