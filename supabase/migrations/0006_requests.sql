-- 0006_requests.sql  (Phase 3)
-- The request engine: service_requests, request_candidates and the RPCs that
-- create, accept, decline, escalate, cancel and move a request.
--
-- Privacy rule (DESIGN.md section 2): a candidate mechanic sees only the
-- approximate `card` on their request_candidates row. They cannot read the
-- service_requests row until they have accepted, and the registration number,
-- phone and exact pin reach them only through request_counterpart() after that.
--
-- Nobody writes these tables directly; every change goes through an RPC.
-- Migrations are append-only: never edit this file after it has been applied.

-- ---------------------------------------------------------------------------
-- service_requests
-- ---------------------------------------------------------------------------
create table public.service_requests (
  id                uuid primary key default gen_random_uuid(),
  client_id         uuid not null references public.profiles (id) on delete cascade,
  vehicle_id        uuid references public.vehicles (id) on delete set null,
  mechanic_id       uuid references public.mechanic_profiles (user_id) on delete set null,
  kind              public.request_kind_t not null default 'sos',
  problem           public.problem_t      not null default 'other',
  description       text,
  triage_note       jsonb       not null default '{}'::jsonb,
  photo_path        text,
  voice_path        text,
  client_lat        double precision not null,
  client_lng        double precision not null,
  address_text      text,
  status            public.request_status_t not null default 'searching',
  search_radius_km  numeric(4, 1) not null default 5,
  escalation_level  int         not null default 0,
  est_min           int,
  est_max           int,
  fuel_type         public.fuel_t,
  fuel_litres       int,
  fuel_amount       numeric(8, 2),
  created_at        timestamptz not null default now(),
  accepted_at       timestamptz,
  arrived_at        timestamptz,
  started_at        timestamptz,
  completed_at      timestamptz,
  cancelled_reason  text,
  constraint request_lat_range   check (client_lat between -90 and 90),
  constraint request_lng_range   check (client_lng between -180 and 180),
  constraint request_radius_range check (search_radius_km between 1 and 25),
  constraint request_level_range check (escalation_level between 0 and 2),
  constraint request_estimate_order check (est_min is null or est_max is null or est_min <= est_max),
  -- Nobody is assigned while the request is still searching.
  constraint request_searching_unassigned check (status <> 'searching' or mechanic_id is null)
);

create index service_requests_client_idx   on public.service_requests (client_id, created_at desc);
create index service_requests_mechanic_idx on public.service_requests (mechanic_id, created_at desc);

-- One open request per client, one open job per mechanic. These indexes are
-- the last line of defence behind the checks inside the RPCs.
create unique index service_requests_one_active_per_client
  on public.service_requests (client_id)
  where status in ('searching', 'accepted', 'en_route', 'arrived', 'in_service');

create unique index service_requests_one_active_per_mechanic
  on public.service_requests (mechanic_id)
  where mechanic_id is not null
    and status in ('accepted', 'en_route', 'arrived', 'in_service');

alter table public.service_requests enable row level security;

-- The client and the assigned mechanic read the row. Candidates do not: they
-- read request_candidates.card instead. mechanic_id stays null until accept.
create policy service_requests_select_parties
  on public.service_requests for select to authenticated
  using (
    client_id = (select auth.uid())
    or mechanic_id = (select auth.uid())
    or public.is_admin()
  );

revoke all on public.service_requests from anon, authenticated;
grant select on public.service_requests to authenticated;

-- ---------------------------------------------------------------------------
-- request_start_codes: the four-digit code the client reads out on arrival.
-- It lives in its own table, not as a column of service_requests, because the
-- assigned mechanic can read their request row (and Realtime would stream the
-- column to them) and must never see the code. Only the client can read it;
-- nobody writes it directly. verify_start_otp (Phase 4) checks it.
-- ---------------------------------------------------------------------------
create table public.request_start_codes (
  request_id  uuid primary key references public.service_requests (id) on delete cascade,
  code        text        not null,
  created_at  timestamptz not null default now(),
  constraint start_code_format check (code ~ '^[0-9]{4}$')
);

alter table public.request_start_codes enable row level security;

create policy request_start_codes_select_client
  on public.request_start_codes for select to authenticated
  using (
    exists (
      select 1 from public.service_requests r
       where r.id = request_start_codes.request_id
         and r.client_id = (select auth.uid())
    )
  );

revoke all on public.request_start_codes from anon, authenticated;
grant select on public.request_start_codes to authenticated;

-- ---------------------------------------------------------------------------
-- request_candidates: who was offered a request, and the card they see
-- ---------------------------------------------------------------------------
create table public.request_candidates (
  request_id    uuid not null references public.service_requests (id) on delete cascade,
  mechanic_id   uuid not null references public.mechanic_profiles (user_id) on delete cascade,
  distance_km   numeric(6, 2) not null,
  score         numeric(5, 4) not null,
  card          jsonb       not null,
  notified_at   timestamptz not null default now(),
  response      public.candidate_resp_t not null default 'pending',
  responded_at  timestamptz,
  primary key (request_id, mechanic_id)
);

create index request_candidates_mechanic_idx
  on public.request_candidates (mechanic_id, response, notified_at desc);

alter table public.request_candidates enable row level security;

create policy request_candidates_select_own_or_client
  on public.request_candidates for select to authenticated
  using (
    mechanic_id = (select auth.uid())
    or exists (
      select 1 from public.service_requests r
       where r.id = request_candidates.request_id
         and r.client_id = (select auth.uid())
    )
    or public.is_admin()
  );

revoke all on public.request_candidates from anon, authenticated;
grant select on public.request_candidates to authenticated;

-- Both tables stream to the apps. Realtime still applies the policies above.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.service_requests;
    alter publication supabase_realtime add table public.request_candidates;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- mechanic_response_speed: the real figure now that cards exist.
-- Average seconds between a card arriving and the mechanic accepting or
-- declining it, over their last 20 answers. 0 s is 1.0, 120 s or more is 0.
-- Expired cards are not answers. No history means 0.5.
-- ---------------------------------------------------------------------------
create or replace function public.mechanic_response_speed(p_mechanic_id uuid)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when count(*) = 0 then 0.5
    else round(1 - least(greatest(avg(extract(epoch from (a.responded_at - a.notified_at))), 0), 120) / 120, 4)
  end
  from (
    select c.responded_at, c.notified_at
      from public.request_candidates c
     where c.mechanic_id = p_mechanic_id
       and c.response in ('accepted', 'declined')
       and c.responded_at is not null
     order by c.responded_at desc
     limit 20
  ) a;
$$;

revoke execute on function public.mechanic_response_speed(uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- _build_card: the approximate view of a request that a candidate sees.
-- First name only, vehicle make and model (never the registration), distance
-- rounded to 0.1 km, the locality text the app sent, and a pin rounded to
-- 0.01 degree (about 1 km). The ETA is a straight-line guess at 25 km/h.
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
  )
  from (select 1) one
  left join public.profiles p on p.id = r.client_id
  left join public.vehicles v on v.id = r.vehicle_id;
$$;

revoke execute on function public._build_card(public.service_requests, numeric)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- _add_candidates: offer a request to the best mechanics inside a radius.
-- Broadcast: up to 10, best score first, only those whose speciality answers
-- the problem. Targeted: exactly the chosen mechanic, whatever their
-- speciality (the client picked them). Mechanics already offered are skipped.
-- Returns how many cards were added.
-- ---------------------------------------------------------------------------
create or replace function public._add_candidates(
  r        public.service_requests,
  p_radius numeric,
  p_only   uuid default null
)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  n int;
begin
  with picked as (
    select e.user_id, e.distance_km, e.score
      from public._eligible_mechanics(r.client_lat, r.client_lng, p_radius, r.problem, r.client_id) e
     where (p_only is null and e.speciality_match) or e.user_id = p_only
     order by e.score desc, e.distance_km
     limit 10
  ), ins as (
    insert into public.request_candidates (request_id, mechanic_id, distance_km, score, card)
    select r.id, k.user_id, k.distance_km, k.score, public._build_card(r, k.distance_km)
      from picked k
    on conflict do nothing
    returning 1
  )
  select count(*)::int into n from ins;
  return n;
end;
$$;

revoke execute on function public._add_candidates(public.service_requests, numeric, uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- create_request
-- ---------------------------------------------------------------------------
create or replace function public.create_request(
  p_kind                public.request_kind_t,
  p_problem             public.problem_t,
  p_lat                 double precision,
  p_lng                 double precision,
  p_vehicle_id          uuid    default null,
  p_description         text    default null,
  p_address_text        text    default null,
  p_triage              jsonb   default '{}'::jsonb,
  p_est_min             int     default null,
  p_est_max             int     default null,
  p_target_mechanic_id  uuid    default null,
  p_search_radius_km    numeric default 5
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  r   public.service_requests;
  n   int;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'that position is not on the map' using errcode = '22023';
  end if;
  if p_search_radius_km is null or p_search_radius_km < 1 or p_search_radius_km > 25 then
    raise exception 'search radius must be 1 to 25 km' using errcode = '22023';
  end if;
  if p_est_min is not null and p_est_max is not null and p_est_min > p_est_max then
    raise exception 'the estimate range is the wrong way round' using errcode = '22023';
  end if;
  if p_triage is null or jsonb_typeof(p_triage) <> 'object' then
    raise exception 'triage note must be an object' using errcode = '22023';
  end if;
  if p_vehicle_id is not null
     and not exists (select 1 from public.vehicles v where v.id = p_vehicle_id and v.owner_id = uid) then
    raise exception 'that vehicle is not in your garage' using errcode = '42501';
  end if;

  begin
    insert into public.service_requests as sr (
      client_id, vehicle_id, kind, problem, description, triage_note,
      client_lat, client_lng, address_text, search_radius_km, est_min, est_max
    )
    values (
      uid, p_vehicle_id, p_kind, p_problem,
      left(nullif(btrim(p_description), ''), 500), p_triage,
      p_lat, p_lng, left(nullif(btrim(p_address_text), ''), 120),
      p_search_radius_km, p_est_min, p_est_max
    )
    returning sr.* into r;
  exception when unique_violation then
    raise exception 'You already have a request in progress. Cancel it first.' using errcode = '55000';
  end;

  n := public._add_candidates(r, p_search_radius_km, p_target_mechanic_id);
  if p_target_mechanic_id is not null and n = 0 then
    raise exception 'That mechanic is not available right now.' using errcode = '55000';
  end if;

  return r.id;
end;
$$;

revoke execute on function public.create_request(
  public.request_kind_t, public.problem_t, double precision, double precision, uuid, text, text, jsonb, int, int, uuid, numeric)
  from public, anon;
grant execute on function public.create_request(
  public.request_kind_t, public.problem_t, double precision, double precision, uuid, text, text, jsonb, int, int, uuid, numeric)
  to authenticated;

-- ---------------------------------------------------------------------------
-- _accept_request_as: the one place a request is assigned.
-- The request row is locked first, so two mechanics accepting at the same
-- instant are serialised: the second waits, then finds the request taken.
-- ---------------------------------------------------------------------------
create or replace function public._accept_request_as(p_request_id uuid, p_mechanic_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r    public.service_requests;
  resp public.candidate_resp_t;
begin
  -- You can only accept what you were offered.
  select c.response into resp
    from public.request_candidates c
   where c.request_id = p_request_id and c.mechanic_id = p_mechanic_id;
  if not found then
    raise exception 'You were not offered this request.' using errcode = '42501';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if r.status = 'searching' and r.mechanic_id is null then
    null;
  elsif r.status in ('accepted', 'en_route', 'arrived', 'in_service', 'completed') then
    raise exception 'Another mechanic has already accepted this request.' using errcode = '55000';
  else
    raise exception 'This request is no longer open.' using errcode = '55000';
  end if;

  -- Read again under the lock: a decline or cancel may have landed meanwhile.
  select c.response into resp
    from public.request_candidates c
   where c.request_id = p_request_id and c.mechanic_id = p_mechanic_id;
  if resp <> 'pending' then
    raise exception 'This request is no longer open to you.' using errcode = '55000';
  end if;

  if not exists (
    select 1 from public.mechanic_profiles m
     where m.user_id = p_mechanic_id and m.verification = 'approved' and m.is_online
  ) then
    raise exception 'Go online to accept requests.' using errcode = '55000';
  end if;

  if exists (
    select 1 from public.service_requests j
     where j.mechanic_id = p_mechanic_id
       and j.status in ('accepted', 'en_route', 'arrived', 'in_service')
  ) then
    raise exception 'You already have an active job. Finish it first.' using errcode = '55000';
  end if;

  begin
    update public.service_requests
       set status      = 'accepted',
           mechanic_id = p_mechanic_id,
           accepted_at = now()
     where id = p_request_id;
    insert into public.request_start_codes (request_id, code)
    values (p_request_id, lpad((floor(random() * 10000))::int::text, 4, '0'))
    on conflict (request_id) do nothing;
  exception when unique_violation then
    raise exception 'You already have an active job. Finish it first.' using errcode = '55000';
  end;

  update public.request_candidates
     set response     = case when mechanic_id = p_mechanic_id then 'accepted'::public.candidate_resp_t
                             else 'expired'::public.candidate_resp_t end,
         responded_at = case when mechanic_id = p_mechanic_id then now() else responded_at end
   where request_id = p_request_id
     and (mechanic_id = p_mechanic_id or response = 'pending');
end;
$$;

revoke execute on function public._accept_request_as(uuid, uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- accept_request
-- ---------------------------------------------------------------------------
create or replace function public.accept_request(p_request_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  perform public._accept_request_as(p_request_id, uid);
end;
$$;

revoke execute on function public.accept_request(uuid) from public, anon;
grant  execute on function public.accept_request(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- decline_request: the mechanic passes. Answering twice is harmless.
-- ---------------------------------------------------------------------------
create or replace function public.decline_request(p_request_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  update public.request_candidates
     set response = 'declined', responded_at = now()
   where request_id = p_request_id and mechanic_id = uid and response = 'pending';

  if not found and not exists (
    select 1 from public.request_candidates c
     where c.request_id = p_request_id and c.mechanic_id = uid
  ) then
    raise exception 'You were not offered this request.' using errcode = '42501';
  end if;
end;
$$;

revoke execute on function public.decline_request(uuid) from public, anon;
grant  execute on function public.decline_request(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- escalate_request: level 0 to 1 widens the radius (5 km to 10 km) and offers
-- the request to the newly reachable mechanics; level 1 to 2 changes nothing
-- but the level, which tells the app to offer a tow or helpline. The request
-- stays open until the client cancels. Level 2 is the end.
-- ---------------------------------------------------------------------------
create or replace function public.escalate_request(p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  r   public.service_requests;
  n   int := 0;
  newr numeric;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests
   where id = p_request_id and client_id = uid for update;
  if not found then
    raise exception 'Only the client can escalate a request.' using errcode = '42501';
  end if;
  if r.status <> 'searching' then
    raise exception 'This request is no longer searching.' using errcode = '55000';
  end if;

  if r.escalation_level >= 2 then
    return jsonb_build_object('level', r.escalation_level, 'radius_km', r.search_radius_km, 'new_candidates', 0);
  end if;

  if r.escalation_level = 0 then
    newr := least(r.search_radius_km * 2, 25);
    update public.service_requests
       set escalation_level = 1, search_radius_km = newr
     where id = r.id
     returning * into r;
    n := public._add_candidates(r, newr);
  else
    update public.service_requests
       set escalation_level = 2
     where id = r.id
     returning * into r;
  end if;

  return jsonb_build_object('level', r.escalation_level, 'radius_km', r.search_radius_km, 'new_candidates', n);
end;
$$;

revoke execute on function public.escalate_request(uuid) from public, anon;
grant  execute on function public.escalate_request(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- cancel_request: the client cancels until the job starts.
-- ---------------------------------------------------------------------------
create or replace function public.cancel_request(p_request_id uuid, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  r   public.service_requests;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if not found or r.client_id <> uid then
    raise exception 'Only the client can cancel a request.' using errcode = '42501';
  end if;
  if r.status not in ('searching', 'accepted', 'en_route', 'arrived') then
    raise exception 'This job can no longer be cancelled.' using errcode = '55000';
  end if;

  update public.service_requests
     set status = 'cancelled',
         cancelled_reason = left(nullif(btrim(p_reason), ''), 200)
   where id = r.id;

  update public.request_candidates
     set response = 'expired'
   where request_id = r.id and response = 'pending';
end;
$$;

revoke execute on function public.cancel_request(uuid, text) from public, anon;
grant  execute on function public.cancel_request(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- set_request_status: the assigned mechanic moves the job one step.
--   accepted -> en_route -> arrived, and in_service -> completed.
-- in_service is entered only by verify_start_otp (Phase 4), so arrived to
-- in_service is refused here. Phase 4 tightens completed (a quote is needed).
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
  uid uuid := (select auth.uid());
  r   public.service_requests;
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
    update public.service_requests set status = 'completed', completed_at = now() where id = r.id;
  else
    raise exception 'That is not a valid next step for this job.' using errcode = '55000';
  end if;
end;
$$;

revoke execute on function public.set_request_status(uuid, public.request_status_t) from public, anon;
grant  execute on function public.set_request_status(uuid, public.request_status_t) to authenticated;

-- ---------------------------------------------------------------------------
-- request_counterpart: the unlock. Once a mechanic has accepted, each side
-- reads the other's details; before that, and for everyone else, nothing.
--   caller is the mechanic: the client's name, phone, vehicle, registration
--                           and exact pin
--   caller is the client:   the mechanic's name, phone, workshop and rating
-- ---------------------------------------------------------------------------
create or replace function public.request_counterpart(p_request_id uuid)
returns table (
  side           text,
  full_name      text,
  phone          text,
  photo_url      text,
  workshop_name  text,
  rating_avg     numeric,
  jobs_count     int,
  vehicle_make   text,
  vehicle_model  text,
  reg_number     text,
  client_lat     double precision,
  client_lng     double precision,
  address_text   text,
  mechanic_lat   double precision,
  mechanic_lng   double precision,
  status         public.request_status_t
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  r   public.service_requests;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests sr where sr.id = p_request_id;
  if not found
     or (uid <> r.client_id and uid is distinct from r.mechanic_id)
     or r.status not in ('accepted', 'en_route', 'arrived', 'in_service') then
    raise exception 'Details unlock when a mechanic accepts.' using errcode = '55000';
  end if;

  if uid = r.mechanic_id then
    return query
    select 'client'::text, p.full_name, p.phone, p.photo_url, null::text, null::numeric, null::int,
           v.make, v.model, v.reg_number, r.client_lat, r.client_lng, r.address_text,
           null::double precision, null::double precision, r.status
      from public.profiles p
      left join public.vehicles v on v.id = r.vehicle_id
     where p.id = r.client_id;
  else
    return query
    select 'mechanic'::text, p.full_name, p.phone, m.photo_url, m.workshop_name, m.rating_avg, m.jobs_count,
           null::text, null::text, null::text, null::double precision, null::double precision, null::text,
           m.lat, m.lng, r.status
      from public.mechanic_profiles m
      join public.profiles p on p.id = m.user_id
     where m.user_id = r.mechanic_id;
  end if;
end;
$$;

revoke execute on function public.request_counterpart(uuid) from public, anon;
grant  execute on function public.request_counterpart(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- demo_bot_act: the minimal bot for single-device demos (Phase 6 completes it).
-- The client of a request can make a simulated mechanic that was offered it
-- accept. It never acts for a real mechanic and never for anyone else's request.
-- Returns the bot's user id.
-- ---------------------------------------------------------------------------
create or replace function public.demo_bot_act(p_request_id uuid, p_action text default 'accept')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  r   public.service_requests;
  bot uuid;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests
   where id = p_request_id and (client_id = uid or public.is_admin());
  if not found then
    raise exception 'That is not your request.' using errcode = '42501';
  end if;
  if p_action is distinct from 'accept' then
    raise exception 'unknown bot action' using errcode = '22023';
  end if;
  if r.status <> 'searching' then
    raise exception 'This request is no longer searching.' using errcode = '55000';
  end if;

  select c.mechanic_id into bot
    from public.request_candidates c
    join public.mechanic_profiles m on m.user_id = c.mechanic_id
   where c.request_id = p_request_id
     and c.response = 'pending'
     and m.is_simulated
     and m.verification = 'approved'
     and m.is_online
   order by c.score desc
   limit 1;
  if bot is null then
    raise exception 'No simulated mechanic was offered this request.' using errcode = '55000';
  end if;

  perform public._accept_request_as(p_request_id, bot);
  return bot;
end;
$$;

revoke execute on function public.demo_bot_act(uuid, text) from public, anon;
grant  execute on function public.demo_bot_act(uuid, text) to authenticated;
