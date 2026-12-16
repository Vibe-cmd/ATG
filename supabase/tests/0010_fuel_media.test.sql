-- ---------------------------------------------------------------------------
-- 0010_fuel_media.test.sql  (Phase 5)
-- Written before the migration. Proves fuel delivery and request media:
--   * demo fuel rates, readable by every signed-in user, changed only by an
--     admin through an audited function;
--   * create_fuel_request: the server prices the order (litres x rate + fee),
--     only 2, 5 or 10 litres of petrol or diesel, one open request at a time;
--   * the order goes only to online mechanics who offer fuel delivery;
--   * the price is fixed when ordered: a later rate change does not touch it,
--     the mechanic cannot quote, finishing the job writes the accepted bill,
--     and the client pays exactly that amount;
--   * a photo and a voice note are readable by the client and, only after
--     accept, by the assigned mechanic (never by a candidate or a stranger).
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0010 applied.
--   A = client, B = another client, F1 = mechanic who offers fuel delivery,
--   F2 = another fuel mechanic, N1 = mechanic who does not, FAR = a fuel
--   mechanic about 30 km away, AD = an admin.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'fu-a@example.invalid',   '{"full_name":"Aarav Kulkarni"}'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'fu-b@example.invalid',   '{"full_name":"Bela Client"}'),
  ('f1f1f1f1-0000-0000-0000-0000000000f1', 'fu-f1@example.invalid',  '{"full_name":"Suresh Kale"}'),
  ('f2f2f2f2-0000-0000-0000-0000000000f2', 'fu-f2@example.invalid',  '{"full_name":"Farhan Sayyed"}'),
  ('11111111-0000-0000-0000-000000000001', 'fu-n1@example.invalid',  '{"full_name":"Rahul Patil"}'),
  ('fafafafa-0000-0000-0000-0000000000fa', 'fu-far@example.invalid', '{"full_name":"Omkar Kulkarni"}'),
  ('99999999-0000-0000-0000-000000000009', 'fu-ad@example.invalid',  '{"full_name":"Admin Anya"}');

update public.profiles set roles = array['client','admin']::public.role_t[]
 where id = '99999999-0000-0000-0000-000000000009';

insert into public.mechanic_profiles
  (user_id, workshop_name, area, specialities, verification, is_online, lat, lng, rating_avg, jobs_count, offers_fuel_delivery)
values
  ('f1f1f1f1-0000-0000-0000-0000000000f1', 'Kale Garage',   'Baner', array['flat_tyre'], 'approved', true, 18.5680, 73.7868, 4.0, 10, true),
  ('f2f2f2f2-0000-0000-0000-0000000000f2', 'Sayyed Motors', 'Baner', array['flat_tyre'], 'approved', true, 18.5600, 73.7900, 4.5, 12, true),
  ('11111111-0000-0000-0000-000000000001', 'Patil Garage',  'Baner', array['flat_tyre'], 'approved', true, 18.5650, 73.7880, 4.9, 30, false),
  ('fafafafa-0000-0000-0000-0000000000fa', 'Far Fuels',     'Katraj', array['flat_tyre'], 'approved', true, 18.8300, 73.9000, 4.0, 5, true);

insert into public.vehicles (owner_id, kind, make, model, fuel, reg_number) values
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'car', 'Maruti', 'Swift', 'petrol', 'MH12 AB 4521'),
  ('bbbbbbbb-0000-0000-0000-00000000000b', 'car', 'Tata',   'Nexon', 'diesel', 'MH14 CD 7788');

create function pg_temp.act(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true)
$$;

-- Orders 5 L of petrol for A at Baner Road, as the app does.
create function pg_temp.order_petrol(litres int default 5) returns uuid language plpgsql as $$
declare rid uuid;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_fuel_request('petrol', litres, 18.5590, 73.7868,
    (select id from public.vehicles where owner_id = 'aaaaaaaa-0000-0000-0000-00000000000a'), 'Baner, Pune');
  reset role;
  return rid;
end $$;

-- 1. The demo rates -----------------------------------------------------------------
do $$
declare p public.fuel_prices; n int;
begin
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  select count(*) into n from public.fuel_prices;
  reset role;
  if n <> 2 then raise exception 'FAIL: expected petrol and diesel rates, found % rows', n; end if;

  select * into p from public.fuel_prices where fuel_type = 'petrol';
  if p.price_per_litre <> 104.50 or p.delivery_fee <> 50 then
    raise exception 'FAIL: the demo petrol rate should be 104.50 + 50, got % + %', p.price_per_litre, p.delivery_fee;
  end if;
  select * into p from public.fuel_prices where fuel_type = 'diesel';
  if p.price_per_litre <> 92.00 or p.delivery_fee <> 50 then
    raise exception 'FAIL: the demo diesel rate should be 92.00 + 50, got % + %', p.price_per_litre, p.delivery_fee;
  end if;

  set local role anon;
  begin perform count(*) from public.fuel_prices;
    raise exception 'FAIL: anon read the fuel rates';
  exception when sqlstate '42501' then null; end;
  reset role;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin update public.fuel_prices set price_per_litre = 1;
    raise exception 'FAIL: a client changed a rate directly';
  exception when sqlstate '42501' then null; end;
  begin insert into public.fuel_prices (fuel_type, price_per_litre, delivery_fee) values ('cng', 70, 0);
    raise exception 'FAIL: a client added a rate directly';
  exception when sqlstate '42501' then null; end;
  begin perform public.admin_set_fuel_price('petrol', 1, 0);
    raise exception 'FAIL: a client used the admin function';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: petrol 104.50 and diesel 92.00 plus a 50 fee, readable when signed in and not writable by clients';
end $$;

-- 2. An admin edits a rate, and it is logged ------------------------------------------------
do $$
declare before_n int; a record; bad text;
begin
  select count(*) into before_n from public.admin_actions;
  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  perform public.admin_set_fuel_price('petrol', 106.25, 55);
  reset role;
  if not exists (select 1 from public.fuel_prices where fuel_type = 'petrol' and price_per_litre = 106.25 and delivery_fee = 55) then
    raise exception 'FAIL: the new petrol rate should be saved';
  end if;
  select * into a from public.admin_actions order by created_at desc, id limit 1;
  if (select count(*) from public.admin_actions) <> before_n + 1 or a.action <> 'fuel_price_set'
     or a.target_type <> 'fuel_price' or a.admin_id <> '99999999-0000-0000-0000-000000000009' then
    raise exception 'FAIL: the audit row is wrong: %', row_to_json(a);
  end if;

  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  begin perform public.admin_set_fuel_price('petrol', 0, 50);
    raise exception 'FAIL: a zero rate was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.admin_set_fuel_price('petrol', -3, 50);
    raise exception 'FAIL: a negative rate was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.admin_set_fuel_price('petrol', 600, 50);
    raise exception 'FAIL: a 600 rupee litre was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.admin_set_fuel_price('petrol', 100, -1);
    raise exception 'FAIL: a negative fee was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.admin_set_fuel_price('cng', 70, 0);
    raise exception 'FAIL: a CNG rate was accepted';
  exception when sqlstate '22023' then null; end;
  reset role;

  -- Put it back for the rest of this file.
  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  perform public.admin_set_fuel_price('petrol', 104.50, 50);
  reset role;
  raise notice 'PASS: an admin edits a rate through the audited function and bad rates are refused';
end $$;

-- 3. create_fuel_request: the server prices the order ----------------------------------------
do $$
declare rid uuid; r public.service_requests;
begin
  rid := pg_temp.order_petrol(5);
  select * into r from public.service_requests where id = rid;
  if r.kind <> 'fuel_delivery' or r.problem <> 'out_of_fuel' or r.status <> 'searching'
     or r.fuel_type <> 'petrol' or r.fuel_litres <> 5 then
    raise exception 'FAIL: the order is wrong: %', row_to_json(r);
  end if;
  -- 5 x 104.50 + 50 = 572.50
  if r.fuel_amount <> 572.50 or r.fuel_rate <> 104.50 or r.fuel_fee <> 50 then
    raise exception 'FAIL: 5 L at 104.50 plus 50 should be 572.50, got % (rate %, fee %)', r.fuel_amount, r.fuel_rate, r.fuel_fee;
  end if;
  if r.est_min <> 573 or r.est_max <> 573 then
    raise exception 'FAIL: the estimate on the card is the fixed price, got % to %', r.est_min, r.est_max;
  end if;
  if r.address_text <> 'Baner, Pune' or r.client_id <> 'aaaaaaaa-0000-0000-0000-00000000000a' then
    raise exception 'FAIL: the client and the locality text should be kept';
  end if;
  raise notice 'PASS: the server prices an order: litres x rate + delivery fee';
end $$;

-- 4. create_fuel_request: input and rules ---------------------------------------------------
do $$
declare rid uuid; vid uuid;
begin
  delete from public.service_requests;
  -- B's vehicle id, read before the role switch (RLS hides it from A).
  select id into vid from public.vehicles where owner_id = 'bbbbbbbb-0000-0000-0000-00000000000b';
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.create_fuel_request('petrol', 3, 18.5590, 73.7868);
    raise exception 'FAIL: 3 litres was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.create_fuel_request('petrol', 20, 18.5590, 73.7868);
    raise exception 'FAIL: 20 litres was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.create_fuel_request('cng', 5, 18.5590, 73.7868);
    raise exception 'FAIL: CNG delivery was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.create_fuel_request('ev', 5, 18.5590, 73.7868);
    raise exception 'FAIL: EV delivery was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.create_fuel_request('petrol', 5, 95, 73.7868);
    raise exception 'FAIL: a latitude of 95 was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.create_fuel_request('petrol', 5, 18.5590, 73.7868, vid);
    raise exception 'FAIL: ordering for someone else''s vehicle was accepted';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- 2, 5 and 10 litres of diesel are fine, one at a time.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_fuel_request('diesel', 10, 18.5590, 73.7868);
  reset role;
  if (select fuel_amount from public.service_requests where id = rid) <> 970.00 then
    raise exception 'FAIL: 10 L of diesel at 92 plus 50 should be 970.00';
  end if;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.create_fuel_request('petrol', 2, 18.5590, 73.7868);
    raise exception 'FAIL: a second open request was accepted';
  exception when sqlstate '55000' then null; end;
  reset role;

  set local role anon;
  begin perform public.create_fuel_request('petrol', 5, 18.5590, 73.7868);
    raise exception 'FAIL: anon ordered fuel';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- The ordinary request function cannot make a fuel order with no price.
  delete from public.service_requests;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.create_request(p_kind => 'fuel_delivery', p_problem => 'out_of_fuel', p_lat => 18.5590, p_lng => 73.7868);
    raise exception 'FAIL: create_request made a fuel order with no price';
  exception when sqlstate '22023' then null; end;
  reset role;
  raise notice 'PASS: only 2, 5 or 10 litres of petrol or diesel, one open request, and no unpriced fuel order';
end $$;

-- 5. Who is offered an order ---------------------------------------------------------------
do $$
declare rid uuid; n int; c jsonb;
begin
  delete from public.service_requests;
  rid := pg_temp.order_petrol(5);
  select count(*) into n from public.request_candidates where request_id = rid;
  if n <> 2 then raise exception 'FAIL: expected the two nearby fuel mechanics, found % candidates', n; end if;
  if exists (select 1 from public.request_candidates where request_id = rid
              and mechanic_id in ('11111111-0000-0000-0000-000000000001', 'fafafafa-0000-0000-0000-0000000000fa')) then
    raise exception 'FAIL: a mechanic with no fuel delivery, or one 30 km away, was offered the order';
  end if;

  select card into c from public.request_candidates where request_id = rid and mechanic_id = 'f1f1f1f1-0000-0000-0000-0000000000f1';
  if c -> 'fuel' is null or c #>> '{fuel,type}' <> 'petrol' or (c #>> '{fuel,litres}')::int <> 5
     or (c #>> '{fuel,amount}')::numeric <> 572.50 then
    raise exception 'FAIL: the card should say petrol, 5 L, 572.50: %', c;
  end if;
  if c ? 'registration' or c ? 'phone' or c::text like '%MH12%' then
    raise exception 'FAIL: the card leaked private details: %', c;
  end if;

  -- An ordinary request's card has no fuel key.
  delete from public.service_requests;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
  reset role;
  if exists (select 1 from public.request_candidates where request_id = rid and card ? 'fuel') then
    raise exception 'FAIL: an ordinary request card should not carry a fuel key';
  end if;
  raise notice 'PASS: an order goes only to nearby mechanics who offer fuel, and the card shows the order, not private details';
end $$;

-- 6. Escalation keeps the order with fuel mechanics -------------------------------------------
do $$
declare rid uuid; res record;
begin
  delete from public.service_requests;
  -- Move FAR to 8 km away: outside 5 km, inside the widened 10 km.
  update public.mechanic_profiles set lat = 18.6300, lng = 73.8200 where user_id = 'fafafafa-0000-0000-0000-0000000000fa';
  rid := pg_temp.order_petrol(5);
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.escalate_request(rid);
  reset role;
  if not exists (select 1 from public.request_candidates where request_id = rid and mechanic_id = 'fafafafa-0000-0000-0000-0000000000fa') then
    raise exception 'FAIL: widening the search should reach the fuel mechanic 8 km away';
  end if;
  if exists (select 1 from public.request_candidates where request_id = rid and mechanic_id = '11111111-0000-0000-0000-000000000001') then
    raise exception 'FAIL: widening the search offered the order to a mechanic with no fuel delivery';
  end if;
  update public.mechanic_profiles set lat = 18.8300, lng = 73.9000 where user_id = 'fafafafa-0000-0000-0000-0000000000fa';
  raise notice 'PASS: widening the search still keeps a fuel order with fuel mechanics';
end $$;

-- 7. The price is fixed when ordered ---------------------------------------------------------------
do $$
declare rid uuid; rid2 uuid;
begin
  delete from public.service_requests;
  rid := pg_temp.order_petrol(5);

  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  perform public.admin_set_fuel_price('petrol', 110, 60);
  reset role;

  if (select fuel_amount from public.service_requests where id = rid) <> 572.50 then
    raise exception 'FAIL: a rate change touched an order already placed';
  end if;

  -- The next order uses the new rate: 5 x 110 + 60 = 610.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.cancel_request(rid);
  reset role;
  rid2 := pg_temp.order_petrol(5);
  if (select fuel_amount from public.service_requests where id = rid2) <> 610.00 then
    raise exception 'FAIL: the next order should use the new rate (610.00), got %',
      (select fuel_amount from public.service_requests where id = rid2);
  end if;

  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  perform public.admin_set_fuel_price('petrol', 104.50, 50);
  reset role;
  raise notice 'PASS: a rate change applies to the next order only';
end $$;

-- 8. Accept, track, start, no quote, finish, pay ------------------------------------------------
do $$
declare rid uuid; code text; q public.quotes; pid uuid; amt numeric; items jsonb;
begin
  delete from public.service_requests;
  rid := pg_temp.order_petrol(5);

  perform pg_temp.act('f1f1f1f1-0000-0000-0000-0000000000f1');
  set local role authenticated;
  perform public.accept_request(rid);
  perform public.set_request_status(rid, 'en_route');
  perform public.set_request_status(rid, 'arrived');
  reset role;
  select s.code into code from public.request_start_codes s where s.request_id = rid;
  set local role authenticated;
  perform public.verify_start_otp(rid, code);

  -- The price is fixed: the mechanic cannot send a quote.
  begin perform public.propose_quote(rid, '[{"label":"Petrol","qty":5,"price":200}]');
    raise exception 'FAIL: the mechanic quoted a fixed-price fuel order';
  exception when sqlstate '55000' then null; end;

  -- Finishing needs no quote from the client: the bill is written for them.
  perform public.set_request_status(rid, 'completed');
  reset role;

  select * into q from public.quotes where request_id = rid;
  if not found or q.status <> 'accepted' or q.total <> 572.50
     or q.mechanic_id <> 'f1f1f1f1-0000-0000-0000-0000000000f1' then
    raise exception 'FAIL: finishing should write an accepted bill of 572.50: %', row_to_json(q);
  end if;
  items := q.items;
  if jsonb_array_length(items) <> 2
     or items -> 0 ->> 'label' <> 'Petrol (5 L)' or (items -> 0 ->> 'qty')::int <> 5 or (items -> 0 ->> 'price')::numeric <> 104.50
     or items -> 1 ->> 'label' <> 'Delivery fee' or (items -> 1 ->> 'price')::numeric <> 50 then
    raise exception 'FAIL: the bill lines are wrong: %', items;
  end if;
  if (select sum((i ->> 'qty')::int * (i ->> 'price')::numeric) from jsonb_array_elements(items) i) <> q.total then
    raise exception 'FAIL: the bill lines do not add up to the total';
  end if;

  -- The client pays exactly that amount, once.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  pid := public.pay_request(rid, 'upi', 'ATG-261216-0001');
  reset role;
  select amount into amt from public.payments where id = pid;
  if amt <> 572.50 then raise exception 'FAIL: the payment should be 572.50, got %', amt; end if;
  set local role authenticated;
  begin perform public.pay_request(rid, 'upi', 'ATG-261216-0002');
    raise exception 'FAIL: a fuel order was paid twice';
  exception when sqlstate '55000' then null; end;
  reset role;

  -- The job shows in the client's history with the bill.
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  if not exists (select 1 from public.job_history('client') h where h.request_id = rid and h.total = 572.50) then
    raise exception 'FAIL: the paid fuel order should be in the client''s history';
  end if;
  reset role;
  raise notice 'PASS: accept, start, no quote, finish writes the bill, the client pays 572.50 once, history shows it';
end $$;

-- 9. An ordinary job is unchanged: a mechanic may still quote ----------------------------------
do $$
declare rid uuid; code text; qid uuid;
begin
  delete from public.service_requests;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  rid := public.create_request(p_kind => 'sos', p_problem => 'flat_tyre', p_lat => 18.5590, p_lng => 73.7868);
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
  qid := public.propose_quote(rid, '[{"label":"Tube repair","qty":1,"price":200}]');
  reset role;
  if qid is null then raise exception 'FAIL: an ordinary job should still be quotable'; end if;
  -- And it cannot finish over an unanswered quote (the Phase 4 rule is intact).
  perform pg_temp.act('11111111-0000-0000-0000-000000000001');
  set local role authenticated;
  begin perform public.set_request_status(rid, 'completed');
    raise exception 'FAIL: an ordinary job finished over an unanswered quote';
  exception when sqlstate '55000' then null; end;
  reset role;
  raise notice 'PASS: ordinary jobs still quote, and still cannot finish over an unanswered quote';
end $$;

-- 10. request-media: the bucket --------------------------------------------------------------
do $$
declare b record;
begin
  select * into b from storage.buckets where id = 'request-media';
  if not found then raise exception 'FAIL: the request-media bucket is missing'; end if;
  if b.public then raise exception 'FAIL: request-media must be private'; end if;
  if b.file_size_limit <> 5242880 then raise exception 'FAIL: request-media is limited to 5 MB, got %', b.file_size_limit; end if;
  if not (b.allowed_mime_types @> array['image/jpeg', 'image/png', 'audio/mp4', 'audio/wav']) then
    raise exception 'FAIL: photos and voice notes should be allowed: %', b.allowed_mime_types;
  end if;
  if b.allowed_mime_types && array['text/html', 'application/pdf', 'image/svg+xml'] then
    raise exception 'FAIL: only photos and audio belong here: %', b.allowed_mime_types;
  end if;
  raise notice 'PASS: request-media is a private 5 MB bucket for photos and audio only';
end $$;

-- 11. request-media: who can write -------------------------------------------------------------
do $$
declare rid uuid; ok_name text; n int;
begin
  delete from public.service_requests;
  rid := pg_temp.order_petrol(5);
  ok_name := 'aaaaaaaa-0000-0000-0000-00000000000a/' || rid || '/photo.jpg';

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  insert into storage.objects (bucket_id, name) values ('request-media', ok_name);
  insert into storage.objects (bucket_id, name) values ('request-media', 'aaaaaaaa-0000-0000-0000-00000000000a/' || rid || '/voice.m4a');
  -- Someone else's folder.
  begin insert into storage.objects (bucket_id, name) values ('request-media', 'bbbbbbbb-0000-0000-0000-00000000000b/' || rid || '/photo.jpg');
    raise exception 'FAIL: A wrote into B''s folder';
  exception when sqlstate '42501' then null; end;
  -- A request that is not theirs.
  begin insert into storage.objects (bucket_id, name) values ('request-media', 'aaaaaaaa-0000-0000-0000-00000000000a/' || gen_random_uuid() || '/photo.jpg');
    raise exception 'FAIL: A wrote media for a request that does not exist';
  exception when sqlstate '42501' then null; end;
  reset role;

  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  begin insert into storage.objects (bucket_id, name) values ('request-media', 'bbbbbbbb-0000-0000-0000-00000000000b/' || rid || '/photo.jpg');
    raise exception 'FAIL: B wrote media into A''s request';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- A mechanic cannot upload for the client's request either.
  perform pg_temp.act('f1f1f1f1-0000-0000-0000-0000000000f1');
  set local role authenticated;
  begin insert into storage.objects (bucket_id, name) values ('request-media', 'f1f1f1f1-0000-0000-0000-0000000000f1/' || rid || '/photo.jpg');
    raise exception 'FAIL: a mechanic uploaded media to a request that is not theirs';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: only the client uploads, only into their own folder, only for their own request';
end $$;

-- 12. request-media: who can read, and when ------------------------------------------------------
do $$
declare rid uuid; n int; nm text;
begin
  delete from public.service_requests; delete from storage.objects;
  rid := pg_temp.order_petrol(5);
  nm := 'aaaaaaaa-0000-0000-0000-00000000000a/' || rid || '/photo.jpg';
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  insert into storage.objects (bucket_id, name) values ('request-media', nm);
  select count(*) into n from storage.objects where bucket_id = 'request-media';
  reset role;
  if n <> 1 then raise exception 'FAIL: the client should read their own photo'; end if;

  -- A candidate who has not accepted sees nothing.
  perform pg_temp.act('f1f1f1f1-0000-0000-0000-0000000000f1');
  set local role authenticated;
  select count(*) into n from storage.objects where bucket_id = 'request-media';
  reset role;
  if n <> 0 then raise exception 'FAIL: a candidate read the photo before accepting'; end if;

  -- After accept, the assigned mechanic reads it; the other candidate does not.
  perform pg_temp.act('f1f1f1f1-0000-0000-0000-0000000000f1');
  set local role authenticated;
  perform public.accept_request(rid);
  select count(*) into n from storage.objects where bucket_id = 'request-media';
  reset role;
  if n <> 1 then raise exception 'FAIL: the assigned mechanic should read the photo after accepting'; end if;

  foreach nm in array array['f2f2f2f2-0000-0000-0000-0000000000f2', 'bbbbbbbb-0000-0000-0000-00000000000b', '11111111-0000-0000-0000-000000000001'] loop
    perform pg_temp.act(nm);
    set local role authenticated;
    select count(*) into n from storage.objects where bucket_id = 'request-media';
    reset role;
    if n <> 0 then raise exception 'FAIL: % read a photo that is not theirs', nm; end if;
  end loop;

  perform pg_temp.act('99999999-0000-0000-0000-000000000009');
  set local role authenticated;
  select count(*) into n from storage.objects where bucket_id = 'request-media';
  reset role;
  if n <> 1 then raise exception 'FAIL: the admin should read the photo'; end if;

  set local role anon;
  select count(*) into n from storage.objects where bucket_id = 'request-media';
  reset role;
  if n <> 0 then raise exception 'FAIL: anon read a photo'; end if;
  raise notice 'PASS: the client reads their media; the mechanic only after accept; candidates, other mechanics, other clients and anon never';
end $$;

-- 13. attach_request_media ----------------------------------------------------------------------
do $$
declare rid uuid; r public.service_requests; p text; v text;
begin
  delete from public.service_requests; delete from storage.objects;
  rid := pg_temp.order_petrol(5);
  p := 'aaaaaaaa-0000-0000-0000-00000000000a/' || rid || '/photo.jpg';
  v := 'aaaaaaaa-0000-0000-0000-00000000000a/' || rid || '/voice.m4a';

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.attach_request_media(rid, p, null);
  reset role;
  select * into r from public.service_requests where id = rid;
  if r.photo_path <> p or r.voice_path is not null then raise exception 'FAIL: the photo path should be set alone: %', row_to_json(r); end if;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  perform public.attach_request_media(rid, null, v);
  reset role;
  select * into r from public.service_requests where id = rid;
  if r.photo_path <> p or r.voice_path <> v then raise exception 'FAIL: both paths should now be set: %', row_to_json(r); end if;

  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.attach_request_media(rid, 'bbbbbbbb-0000-0000-0000-00000000000b/' || rid || '/photo.jpg', null);
    raise exception 'FAIL: a path in someone else''s folder was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.attach_request_media(rid, 'aaaaaaaa-0000-0000-0000-00000000000a/' || gen_random_uuid() || '/photo.jpg', null);
    raise exception 'FAIL: a path for another request was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.attach_request_media(rid, 'aaaaaaaa-0000-0000-0000-00000000000a/' || rid || '/../x.jpg', null);
    raise exception 'FAIL: a path with .. was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.attach_request_media(rid, null, 'aaaaaaaa-0000-0000-0000-00000000000a/' || rid || '/voice.exe');
    raise exception 'FAIL: an .exe voice note was accepted';
  exception when sqlstate '22023' then null; end;
  begin perform public.attach_request_media(rid, null, null);
    raise exception 'FAIL: attaching nothing was accepted';
  exception when sqlstate '22023' then null; end;
  reset role;

  -- Only the client attaches; a mechanic and a stranger cannot.
  perform pg_temp.act('bbbbbbbb-0000-0000-0000-00000000000b');
  set local role authenticated;
  begin perform public.attach_request_media(rid, p, null);
    raise exception 'FAIL: a stranger attached media';
  exception when sqlstate '42501' then null; end;
  reset role;
  perform pg_temp.act('f1f1f1f1-0000-0000-0000-0000000000f1');
  set local role authenticated;
  begin perform public.attach_request_media(rid, p, null);
    raise exception 'FAIL: a mechanic attached media';
  exception when sqlstate '42501' then null; end;
  reset role;

  -- A finished request takes no new media.
  update public.service_requests set status = 'cancelled' where id = rid;
  perform pg_temp.act('aaaaaaaa-0000-0000-0000-00000000000a');
  set local role authenticated;
  begin perform public.attach_request_media(rid, p, null);
    raise exception 'FAIL: media was attached to a cancelled request';
  exception when sqlstate '55000' then null; end;
  reset role;

  set local role anon;
  begin perform public.attach_request_media(rid, p, null);
    raise exception 'FAIL: anon attached media';
  exception when sqlstate '42501' then null; end;
  reset role;
  raise notice 'PASS: only the client attaches media, with paths inside their own request folder, while the request is open';
end $$;

-- 14. Realtime and RLS --------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['fuel_prices'] loop
    if not (select relrowsecurity from pg_class where oid = ('public.' || t)::regclass) then
      raise exception 'FAIL: row level security is off on %', t;
    end if;
  end loop;
  raise notice 'PASS: row level security is on for fuel_prices';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
