-- 0010_fuel_media.sql  (Phase 5)
-- Fuel delivery (simulated) and photo / voice notes on a request.
--
--   fuel_prices          demo rates for petrol and diesel, edited by an admin
--   create_fuel_request  the server prices the order and offers it only to
--                        mechanics who deliver fuel
--   set_request_status   replaced: finishing a fuel order writes the bill, so
--                        the client pays the price they were shown (no quote)
--   request-media        private bucket for one photo and one voice note per
--                        request; readable by the client and, after accept,
--                        by the assigned mechanic only
--
-- All rates are DEMO values. No money moves (payment is simulated, L-023).
-- Migrations are append-only: never edit this file after it has been applied.

-- ---------------------------------------------------------------------------
-- fuel_prices
-- ---------------------------------------------------------------------------
create table public.fuel_prices (
  fuel_type        public.fuel_t primary key,
  price_per_litre  numeric(6, 2)  not null,
  delivery_fee     numeric(6, 2)  not null default 0,
  updated_at       timestamptz    not null default now(),
  constraint fuel_prices_fuel_known check (fuel_type in ('petrol', 'diesel')),
  constraint fuel_prices_rate_range check (price_per_litre > 0 and price_per_litre <= 500),
  constraint fuel_prices_fee_range  check (delivery_fee >= 0 and delivery_fee <= 1000)
);

alter table public.fuel_prices enable row level security;

create policy fuel_prices_select_signed_in
  on public.fuel_prices for select to authenticated
  using (true);

revoke all on public.fuel_prices from anon, authenticated;
grant select on public.fuel_prices to authenticated;

-- Demo rates, not real pump prices.
insert into public.fuel_prices (fuel_type, price_per_litre, delivery_fee) values
  ('petrol', 104.50, 50),
  ('diesel',  92.00, 50);

create or replace function public.admin_set_fuel_price(
  p_fuel  public.fuel_t,
  p_price numeric,
  p_fee   numeric
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid    uuid := (select auth.uid());
  price_ numeric;
  fee_   numeric;
begin
  if uid is null or not public.is_admin() then
    raise exception 'admins only' using errcode = '42501';
  end if;
  if p_fuel is null or p_fuel not in ('petrol', 'diesel') then
    raise exception 'Only petrol and diesel have a delivery rate.' using errcode = '22023';
  end if;
  if p_price is null or p_price <= 0 or p_price > 500 then
    raise exception 'The price per litre is more than 0 and at most 500.' using errcode = '22023';
  end if;
  if p_fee is null or p_fee < 0 or p_fee > 1000 then
    raise exception 'The delivery fee is 0 to 1000.' using errcode = '22023';
  end if;
  price_ := round(p_price, 2);
  fee_   := round(p_fee, 2);

  update public.fuel_prices
     set price_per_litre = price_, delivery_fee = fee_, updated_at = now()
   where fuel_type = p_fuel;

  insert into public.admin_actions (admin_id, action, target_type, target_id, note)
  values (uid, 'fuel_price_set', 'fuel_price', null,
          p_fuel::text || ': ' || price_::text || ' per litre + ' || fee_::text);
end;
$$;

revoke execute on function public.admin_set_fuel_price(public.fuel_t, numeric, numeric) from public, anon;
grant  execute on function public.admin_set_fuel_price(public.fuel_t, numeric, numeric) to authenticated;

-- ---------------------------------------------------------------------------
-- The price of an order is fixed when it is placed: the rate and the fee are
-- kept on the request, so a later rate change cannot touch it.
-- ---------------------------------------------------------------------------
alter table public.service_requests
  add column fuel_rate numeric(6, 2),
  add column fuel_fee  numeric(6, 2);

-- A fuel order must come from create_fuel_request (it is the only thing that
-- sets the price). Without this, create_request could make an unpriced one.
create or replace function public._require_priced_fuel_order()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.kind = 'fuel_delivery' and new.fuel_amount is null then
    raise exception 'Order fuel delivery from the fuel screen.' using errcode = '22023';
  end if;
  return new;
end;
$$;

create trigger service_requests_priced_fuel_order
  before insert on public.service_requests
  for each row execute function public._require_priced_fuel_order();

-- ---------------------------------------------------------------------------
-- _build_card: as in 0006, and a fuel order's card also says what was ordered.
-- Ordinary cards are unchanged (no `fuel` key).
-- ---------------------------------------------------------------------------
create or replace function public._build_card(r public.service_requests, p_distance numeric)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'client_name', coalesce(nullif(split_part(btrim(p.full_name), ' ', 1), ''), 'Client'),
    'kind',        r.kind,
    'problem',     r.problem,
    'vehicle',     case when v.id is null then null
                        else jsonb_build_object('kind', v.kind, 'make', v.make, 'model', v.model, 'fuel', v.fuel) end,
    'description', left(r.description, 200),
    'triage',      r.triage_note,
    'area',        r.address_text,
    'distance_km', round(p_distance, 1),
    'eta_min',     greatest(1, ceil(p_distance / 25 * 60))::int,
    'est_min',     r.est_min,
    'est_max',     r.est_max,
    'approx_lat',  round(r.client_lat::numeric, 2),
    'approx_lng',  round(r.client_lng::numeric, 2)
  ) || case when r.kind = 'fuel_delivery'
            then jsonb_build_object('fuel', jsonb_build_object(
                   'type', r.fuel_type, 'litres', r.fuel_litres, 'amount', r.fuel_amount))
            else '{}'::jsonb end
  from (select 1) one
  left join public.profiles p on p.id = r.client_id
  left join public.vehicles v on v.id = r.vehicle_id;
$$;

revoke execute on function public._build_card(public.service_requests, numeric)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- create_fuel_request: 2, 5 or 10 litres of petrol or diesel. The server works
-- out litres x rate + delivery fee. The order goes to online mechanics near
-- the client who offer fuel delivery: the problem is out_of_fuel, which
-- problem_matches() answers with offers_fuel_delivery, and widening the search
-- keeps that rule because it goes through the same function.
-- ---------------------------------------------------------------------------
create or replace function public.create_fuel_request(
  p_fuel             public.fuel_t,
  p_litres           int,
  p_lat              double precision,
  p_lng              double precision,
  p_vehicle_id       uuid    default null,
  p_address_text     text    default null,
  p_triage           jsonb   default '{}'::jsonb,
  p_search_radius_km numeric default 5
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid    uuid := (select auth.uid());
  price  public.fuel_prices;
  amount numeric;
  r      public.service_requests;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if p_fuel is null or p_fuel not in ('petrol', 'diesel') then
    raise exception 'Fuel delivery is petrol or diesel only.' using errcode = '22023';
  end if;
  if p_litres is null or p_litres not in (2, 5, 10) then
    raise exception 'Choose 2, 5 or 10 litres.' using errcode = '22023';
  end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'that position is not on the map' using errcode = '22023';
  end if;
  if p_search_radius_km is null or p_search_radius_km < 1 or p_search_radius_km > 25 then
    raise exception 'search radius must be 1 to 25 km' using errcode = '22023';
  end if;
  if p_triage is null or jsonb_typeof(p_triage) <> 'object' then
    raise exception 'triage note must be an object' using errcode = '22023';
  end if;
  if p_vehicle_id is not null
     and not exists (select 1 from public.vehicles v where v.id = p_vehicle_id and v.owner_id = uid) then
    raise exception 'that vehicle is not in your garage' using errcode = '42501';
  end if;

  select * into price from public.fuel_prices where fuel_type = p_fuel;
  if not found then
    raise exception 'There is no rate for that fuel yet.' using errcode = '55000';
  end if;
  amount := round(p_litres * price.price_per_litre + price.delivery_fee, 2);

  begin
    insert into public.service_requests as sr (
      client_id, vehicle_id, kind, problem, triage_note,
      client_lat, client_lng, address_text, search_radius_km, est_min, est_max,
      fuel_type, fuel_litres, fuel_amount, fuel_rate, fuel_fee
    )
    values (
      uid, p_vehicle_id, 'fuel_delivery', 'out_of_fuel', p_triage,
      p_lat, p_lng, left(nullif(btrim(p_address_text), ''), 120),
      p_search_radius_km, round(amount)::int, round(amount)::int,
      p_fuel, p_litres, amount, price.price_per_litre, price.delivery_fee
    )
    returning sr.* into r;
  exception when unique_violation then
    raise exception 'You already have a request in progress. Cancel it first.' using errcode = '55000';
  end;

  perform public._add_candidates(r, p_search_radius_km, null);
  return r.id;
end;
$$;

revoke execute on function public.create_fuel_request(
  public.fuel_t, int, double precision, double precision, uuid, text, jsonb, numeric)
  from public, anon;
grant  execute on function public.create_fuel_request(
  public.fuel_t, int, double precision, double precision, uuid, text, jsonb, numeric)
  to authenticated;

-- ---------------------------------------------------------------------------
-- A fuel order has a fixed price, so a mechanic cannot quote one. Only
-- set_request_status writes its bill (it sets atg.fuel_fixed_quote first).
-- ---------------------------------------------------------------------------
create or replace function public._quotes_fuel_fixed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from public.service_requests r where r.id = new.request_id and r.kind = 'fuel_delivery')
     and coalesce(current_setting('atg.fuel_fixed_quote', true), '') <> new.request_id::text then
    raise exception 'A fuel delivery has a fixed price. No quote is needed.' using errcode = '55000';
  end if;
  return new;
end;
$$;

create trigger quotes_fuel_fixed
  before insert on public.quotes
  for each row execute function public._quotes_fuel_fixed();

-- ---------------------------------------------------------------------------
-- set_request_status: replaces the 0008 version. The only change is the
-- completed step for a fuel order: the bill (litres at the rate, then the
-- delivery fee) is written as an accepted quote at the price that was shown,
-- so payment, invoice and history work as for any job.
-- ---------------------------------------------------------------------------
create or replace function public.set_request_status(
  p_request_id uuid,
  p_status     public.request_status_t
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid   uuid := (select auth.uid());
  r     public.service_requests;
  lines jsonb;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if not found or r.mechanic_id is distinct from uid then
    raise exception 'Only the assigned mechanic can change this job.' using errcode = '42501';
  end if;

  if r.status = 'accepted' and p_status = 'en_route' then
    update public.service_requests set status = 'en_route' where id = r.id;
  elsif r.status = 'en_route' and p_status = 'arrived' then
    update public.service_requests set status = 'arrived', arrived_at = now() where id = r.id;
  elsif r.status = 'arrived' and p_status = 'in_service' then
    raise exception 'The job starts when the client''s start code is entered.' using errcode = '55000';
  elsif r.status = 'in_service' and p_status = 'completed' then
    if r.kind = 'fuel_delivery' then
      if not exists (select 1 from public.quotes q where q.request_id = r.id) then
        lines := jsonb_build_array(jsonb_build_object(
          'label', initcap(r.fuel_type::text) || ' (' || r.fuel_litres || ' L)',
          'qty',   r.fuel_litres,
          'price', r.fuel_rate));
        if r.fuel_fee > 0 then
          lines := lines || jsonb_build_array(jsonb_build_object(
            'label', 'Delivery fee', 'qty', 1, 'price', r.fuel_fee));
        end if;
        perform set_config('atg.fuel_fixed_quote', r.id::text, true);
        insert into public.quotes (request_id, mechanic_id, items, total, status, responded_at)
        values (r.id, uid, lines, r.fuel_amount, 'accepted', now());
      end if;
    elsif exists (select 1 from public.quotes q where q.request_id = r.id)
       and not exists (select 1 from public.quotes q where q.request_id = r.id and q.status = 'accepted') then
      raise exception 'The client has not accepted the quote yet.' using errcode = '55000';
    end if;
    update public.service_requests set status = 'completed', completed_at = now() where id = r.id;
  else
    raise exception 'That is not a valid next step for this job.' using errcode = '55000';
  end if;
end;
$$;

revoke execute on function public.set_request_status(uuid, public.request_status_t) from public, anon;
grant  execute on function public.set_request_status(uuid, public.request_status_t) to authenticated;

-- ---------------------------------------------------------------------------
-- request-media: one photo and one voice note per request
--   <client id>/<request id>/photo.<ext>   and   .../voice.<ext>
-- The client uploads into their own folder for their own open request. The
-- mechanic reads only once they are the assigned mechanic, which happens at
-- accept; a candidate who has not accepted never can.
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'request-media', 'request-media', false, 5242880,
  array['image/jpeg', 'image/png', 'image/webp',
        'audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac', 'audio/mpeg',
        'audio/wav', 'audio/x-wav']
)
on conflict (id) do nothing;

create policy request_media_insert_client
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'request-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and exists (
      select 1 from public.service_requests r
       where r.id::text = (storage.foldername(name))[2]
         and r.client_id = (select auth.uid())
         and r.status in ('searching', 'accepted', 'en_route', 'arrived', 'in_service')
    )
  );

create policy request_media_update_client
  on storage.objects for update to authenticated
  using (
    bucket_id = 'request-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'request-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and exists (
      select 1 from public.service_requests r
       where r.id::text = (storage.foldername(name))[2]
         and r.client_id = (select auth.uid())
         and r.status in ('searching', 'accepted', 'en_route', 'arrived', 'in_service')
    )
  );

create policy request_media_select_parties
  on storage.objects for select to authenticated
  using (
    bucket_id = 'request-media'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or public.is_admin()
      or exists (
        select 1 from public.service_requests r
         where r.id::text = (storage.foldername(name))[2]
           and r.mechanic_id = (select auth.uid())
      )
    )
  );

-- ---------------------------------------------------------------------------
-- attach_request_media: the client records which uploaded files belong to the
-- request. A null argument leaves that file as it was. The paths must sit in
-- the client's own folder for this request, so a client cannot point a request
-- at someone else's file.
-- ---------------------------------------------------------------------------
create or replace function public.attach_request_media(
  p_request_id uuid,
  p_photo_path text default null,
  p_voice_path text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid    uuid := (select auth.uid());
  r      public.service_requests;
  prefix text;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if p_photo_path is null and p_voice_path is null then
    raise exception 'Attach a photo or a voice note.' using errcode = '22023';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if not found or r.client_id <> uid then
    raise exception 'Only the client can add to a request.' using errcode = '42501';
  end if;
  if r.status not in ('searching', 'accepted', 'en_route', 'arrived', 'in_service') then
    raise exception 'This request is finished.' using errcode = '55000';
  end if;

  prefix := uid::text || '/' || r.id::text || '/';
  if p_photo_path is not null
     and p_photo_path !~ ('^' || prefix || 'photo\.(jpg|jpeg|png|webp)$') then
    raise exception 'That photo is not in your folder for this request.' using errcode = '22023';
  end if;
  if p_voice_path is not null
     and p_voice_path !~ ('^' || prefix || 'voice\.(m4a|aac|mp3|wav)$') then
    raise exception 'That voice note is not in your folder for this request.' using errcode = '22023';
  end if;

  update public.service_requests
     set photo_path = coalesce(p_photo_path, photo_path),
         voice_path = coalesce(p_voice_path, voice_path)
   where id = r.id;
end;
$$;

revoke execute on function public.attach_request_media(uuid, text, text) from public, anon;
grant  execute on function public.attach_request_media(uuid, text, text) to authenticated;
