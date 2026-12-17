-- ---------------------------------------------------------------------------
-- 0013_demo.sql  (Phase 6, Demo Director)
--
-- The server side of the Demo Director:
--   demo_registry   which accounts belong to the demo, so a reset can wipe them
--                   and nobody else. No policies: nothing reads or writes it
--                   through the API. Rows are written by demo_seed and by
--                   supabase/seed/demo_accounts.sql (run in the SQL editor).
--   demo_seed()     admin only. Registers every simulated mechanic as a bot
--                   with a baseline (rating, jobs) and brings the bots online.
--   demo_reset()    admin only. Puts the demo back to the state it started in
--                   (see the function). Under a second.
--   demo_bot_act()  replaces the 0006 two-argument version. The client of a
--                   request drives a SIMULATED mechanic through accept, en
--                   route, arrived, start, quote and complete. It runs the
--                   real RPCs as that mechanic, so every rule still applies.
--
-- Numbering: the build plan called this 0012_demo; 0012 became crash, so the
-- demo is 0013 and the optional admin_stats (item 6) would be 0014.
-- Migrations are append-only: never edit this file after it has been applied.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- demo_registry
-- ---------------------------------------------------------------------------
create table public.demo_registry (
  user_id      uuid primary key references public.profiles (id) on delete cascade,
  who          text        not null,
  base_rating  numeric(2, 1),
  base_jobs    int,
  created_at   timestamptz not null default now(),
  constraint demo_registry_who_known check (who in ('client', 'mechanic', 'admin', 'presenter', 'bot')),
  constraint demo_registry_baseline_pair check ((base_rating is null) = (base_jobs is null))
);

alter table public.demo_registry enable row level security;

-- No policies on purpose: every statement through the API is refused. Only the
-- security definer functions below (and the SQL editor) touch the table.
revoke all on public.demo_registry from anon, authenticated;

-- ---------------------------------------------------------------------------
-- demo_seed
-- ---------------------------------------------------------------------------
create or replace function public.demo_seed()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null or not public.is_admin() then
    raise exception 'admins only' using errcode = '42501';
  end if;

  -- The first seed fixes the baseline; running it again keeps it.
  insert into public.demo_registry (user_id, who, base_rating, base_jobs)
  select m.user_id, 'bot', m.rating_avg, m.jobs_count
    from public.mechanic_profiles m
   where m.is_simulated
  on conflict (user_id) do nothing;

  update public.mechanic_profiles
     set is_online = true, last_seen = now()
   where is_simulated and verification = 'approved';

  return jsonb_build_object(
    'bots',     (select count(*) from public.demo_registry where who = 'bot'),
    'accounts', (select count(*) from public.demo_registry where who <> 'bot'));
end;
$$;

revoke execute on function public.demo_seed() from public, anon;
grant  execute on function public.demo_seed() to authenticated;

-- ---------------------------------------------------------------------------
-- demo_reset
-- Wipes what a demo run creates, for the registered demo accounts only:
--   * their requests (and with them candidates, start codes, messages, quotes,
--     payments and reviews), emergency events, crash events and SMS;
--   * the rating and job count of the bots and of the demo mechanic go back to
--     their baseline, and the bots are online again;
--   * the fuel rates go back to the demo rates of migration 0010;
--   * the presenter loses the mechanic profile (and its documents) and the
--     mechanic role that scene 5 gave them, and is a client again.
-- Settings (crash settings, vehicles) stay. Files in storage stay: deleting
-- rows from storage.objects does not delete the file, so the buckets keep a
-- few orphans (see limitations).
-- ---------------------------------------------------------------------------
create or replace function public.demo_reset()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  n_req int; n_emg int; n_crash int; n_sms int;
begin
  if uid is null or not public.is_admin() then
    raise exception 'admins only' using errcode = '42501';
  end if;

  delete from public.service_requests
   where client_id in (select r.user_id from public.demo_registry r where r.who <> 'bot');
  get diagnostics n_req = row_count;

  delete from public.emergency_events
   where user_id in (select r.user_id from public.demo_registry r where r.who <> 'bot');
  get diagnostics n_emg = row_count;

  delete from public.crash_events
   where user_id in (select r.user_id from public.demo_registry r where r.who <> 'bot');
  get diagnostics n_crash = row_count;

  delete from public.sms_outbox
   where to_user_id in (select r.user_id from public.demo_registry r where r.who <> 'bot');
  get diagnostics n_sms = row_count;

  -- The presenter becomes a client (and admin) again.
  delete from public.mechanic_profiles
   where user_id in (select r.user_id from public.demo_registry r where r.who = 'presenter');
  update public.profiles
     set roles       = array_remove(roles, 'mechanic'::public.role_t),
         active_role = case when active_role = 'mechanic' then 'client'::public.role_t else active_role end
   where id in (select r.user_id from public.demo_registry r where r.who = 'presenter')
     and 'mechanic'::public.role_t = any (roles);

  -- Ratings and job counts back to the baseline; the bots back online.
  update public.mechanic_profiles m
     set rating_avg = r.base_rating, jobs_count = r.base_jobs
    from public.demo_registry r
   where r.user_id = m.user_id
     and r.who in ('bot', 'mechanic')
     and r.base_rating is not null;
  update public.mechanic_profiles
     set is_online = true, last_seen = now()
   where is_simulated and verification = 'approved';

  -- Demo fuel rates (migration 0010), not real pump prices.
  update public.fuel_prices set price_per_litre = 104.50, delivery_fee = 50, updated_at = now()
   where fuel_type = 'petrol';
  update public.fuel_prices set price_per_litre = 92.00, delivery_fee = 50, updated_at = now()
   where fuel_type = 'diesel';

  return jsonb_build_object(
    'requests', n_req, 'emergency_events', n_emg, 'crash_events', n_crash, 'sms', n_sms);
end;
$$;

revoke execute on function public.demo_reset() from public, anon;
grant  execute on function public.demo_reset() to authenticated;

-- ---------------------------------------------------------------------------
-- demo_bot_act: replaces the 0006 version (uuid, text). The old signature is
-- dropped so PostgREST never sees two candidates for one call.
--
--   accept     the best simulated mechanic that was offered the request takes it
--   en_route, arrived, start, quote, complete
--              the same simulated mechanic does the next step. start reads the
--              client's code on the server; quote sends p_payload.items (or a
--              default two-line bill); complete needs the client to have
--              accepted the quote (a fuel order has a fixed price: no quote).
--
-- Only the client of the request (or an admin) may ask. The bot acts only for a
-- mechanic whose profile is_simulated: a real mechanic's job is refused. The
-- steps run the real RPCs with the bot as auth.uid(), then the caller's own
-- claims are put back.
-- Returns the bot's user id.
-- ---------------------------------------------------------------------------
drop function if exists public.demo_bot_act(uuid, text);

create or replace function public.demo_bot_act(
  p_request_id uuid,
  p_action     text  default 'accept',
  p_payload    jsonb default '{}'::jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid     uuid := (select auth.uid());
  r       public.service_requests;
  bot     uuid;
  saved   text;
  saved_s text;
  code_   text;
  res     jsonb;
  items   jsonb;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests
   where id = p_request_id and (client_id = uid or public.is_admin());
  if not found then
    raise exception 'That is not your request.' using errcode = '42501';
  end if;
  if p_action is null
     or p_action not in ('accept', 'en_route', 'arrived', 'start', 'quote', 'complete') then
    raise exception 'unknown bot action' using errcode = '22023';
  end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'the payload must be an object' using errcode = '22023';
  end if;

  if p_action = 'accept' then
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
  end if;

  -- Every other step belongs to the mechanic who holds the job.
  if r.mechanic_id is null then
    raise exception 'Nobody has accepted this request yet.' using errcode = '55000';
  end if;
  if not exists (select 1 from public.mechanic_profiles m
                  where m.user_id = r.mechanic_id and m.is_simulated) then
    raise exception 'The demo bot acts only for simulated mechanics.' using errcode = '42501';
  end if;
  bot := r.mechanic_id;

  saved   := current_setting('request.jwt.claims', true);
  saved_s := current_setting('request.jwt.claim.sub', true);
  begin
    perform set_config('request.jwt.claims',
      json_build_object('sub', bot::text, 'role', 'authenticated')::text, true);
    perform set_config('request.jwt.claim.sub', bot::text, true);

    if p_action = 'en_route' then
      perform public.set_request_status(r.id, 'en_route');
    elsif p_action = 'arrived' then
      perform public.set_request_status(r.id, 'arrived');
    elsif p_action = 'start' then
      select sc.code into code_ from public.request_start_codes sc where sc.request_id = r.id;
      res := public.verify_start_otp(r.id, code_);
      if not coalesce((res ->> 'ok')::boolean, false) then
        raise exception 'The start code was not accepted.' using errcode = '55000';
      end if;
    elsif p_action = 'quote' then
      if r.kind = 'fuel_delivery' then
        raise exception 'A fuel delivery has a fixed price. No quote is needed.' using errcode = '55000';
      end if;
      items := coalesce(p_payload -> 'items', jsonb_build_array(
        jsonb_build_object('label', 'Labour',              'qty', 1, 'price', 350),
        jsonb_build_object('label', 'Parts and materials', 'qty', 1, 'price', 250)));
      perform public.propose_quote(r.id, items);
    else
      perform public.set_request_status(r.id, 'completed');
    end if;
  exception when others then
    perform set_config('request.jwt.claims', coalesce(saved, ''), true);
    perform set_config('request.jwt.claim.sub', coalesce(saved_s, ''), true);
    raise;
  end;

  perform set_config('request.jwt.claims', coalesce(saved, ''), true);
  perform set_config('request.jwt.claim.sub', coalesce(saved_s, ''), true);
  return bot;
end;
$$;

revoke execute on function public.demo_bot_act(uuid, text, jsonb) from public, anon;
grant  execute on function public.demo_bot_act(uuid, text, jsonb) to authenticated;
