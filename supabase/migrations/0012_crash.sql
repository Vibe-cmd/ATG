-- 0012_crash.sql  (Phase 6)
-- Crash detection: each user's settings and a log of what each detected crash
-- turned into (cancelled, SOS sent, or a test run that sent nothing).
--
-- Nobody writes these tables from the app directly:
--   crash_settings  saved through save_crash_settings (ranges checked here)
--   crash_events    written only by log_crash_event
-- The detector itself runs in the app (a foreground heuristic, DESIGN.md
-- section 6); the server only stores the numbers and the outcomes.
-- Migrations are append-only: never edit this file after it has been applied.

-- ---------------------------------------------------------------------------
-- crash_settings: one row per user
-- ---------------------------------------------------------------------------
create table public.crash_settings (
  user_id            uuid primary key references public.profiles (id) on delete cascade,
  enabled            boolean            not null default false,
  preset             public.crash_preset_t not null default 'medium',
  threshold_g        numeric(3, 1)      not null default 4.0,
  stillness_seconds  int                not null default 6,
  countdown_seconds  int                not null default 20,
  require_driving    boolean            not null default true,
  min_speed_kmh      int                not null default 15,
  alert_contact      boolean            not null default true,
  auto_open_sos      boolean            not null default true,
  updated_at         timestamptz        not null default now(),
  constraint crash_settings_threshold_range  check (threshold_g between 1.5 and 10),
  constraint crash_settings_stillness_range  check (stillness_seconds between 1 and 15),
  constraint crash_settings_countdown_range  check (countdown_seconds between 5 and 60),
  constraint crash_settings_min_speed_range  check (min_speed_kmh between 0 and 120)
);

alter table public.crash_settings enable row level security;

create policy crash_settings_select_own
  on public.crash_settings for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

revoke all on public.crash_settings from anon, authenticated;
grant select on public.crash_settings to authenticated;

-- ---------------------------------------------------------------------------
-- crash_events: what each detected crash turned into
-- request_id is cleared (not the row deleted) if the request is removed.
-- ---------------------------------------------------------------------------
create table public.crash_events (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles (id) on delete cascade,
  peak_g        numeric(4, 1) not null,
  stillness_ok  boolean       not null,
  outcome       public.crash_outcome_t not null,
  request_id    uuid references public.service_requests (id) on delete set null,
  created_at    timestamptz   not null default now(),
  constraint crash_events_peak_range check (peak_g > 0 and peak_g <= 50)
);

create index crash_events_user_idx on public.crash_events (user_id, created_at desc);

alter table public.crash_events enable row level security;

create policy crash_events_select_own
  on public.crash_events for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

revoke all on public.crash_events from anon, authenticated;
grant select on public.crash_events to authenticated;

-- ---------------------------------------------------------------------------
-- save_crash_settings: create or update the caller's row
-- ---------------------------------------------------------------------------
create or replace function public.save_crash_settings(
  p_enabled            boolean,
  p_preset             public.crash_preset_t,
  p_threshold_g        numeric,
  p_stillness_seconds  int,
  p_countdown_seconds  int,
  p_require_driving    boolean,
  p_min_speed_kmh      int,
  p_alert_contact      boolean,
  p_auto_open_sos      boolean
)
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
  if p_enabled is null or p_preset is null or p_require_driving is null
     or p_alert_contact is null or p_auto_open_sos is null then
    raise exception 'Every crash setting needs a value.' using errcode = '22023';
  end if;
  if p_threshold_g is null or p_threshold_g < 1.5 or p_threshold_g > 10 then
    raise exception 'The impact threshold is 1.5 to 10 g.' using errcode = '22023';
  end if;
  if p_stillness_seconds is null or p_stillness_seconds < 1 or p_stillness_seconds > 15 then
    raise exception 'The stillness time is 1 to 15 seconds.' using errcode = '22023';
  end if;
  if p_countdown_seconds is null or p_countdown_seconds < 5 or p_countdown_seconds > 60 then
    raise exception 'The countdown is 5 to 60 seconds.' using errcode = '22023';
  end if;
  if p_min_speed_kmh is null or p_min_speed_kmh < 0 or p_min_speed_kmh > 120 then
    raise exception 'The minimum speed is 0 to 120 km/h.' using errcode = '22023';
  end if;

  insert into public.crash_settings as s (
    user_id, enabled, preset, threshold_g, stillness_seconds, countdown_seconds,
    require_driving, min_speed_kmh, alert_contact, auto_open_sos, updated_at
  )
  values (
    uid, p_enabled, p_preset, round(p_threshold_g, 1), p_stillness_seconds, p_countdown_seconds,
    p_require_driving, p_min_speed_kmh, p_alert_contact, p_auto_open_sos, now()
  )
  on conflict (user_id) do update
    set enabled           = excluded.enabled,
        preset            = excluded.preset,
        threshold_g       = excluded.threshold_g,
        stillness_seconds = excluded.stillness_seconds,
        countdown_seconds = excluded.countdown_seconds,
        require_driving   = excluded.require_driving,
        min_speed_kmh     = excluded.min_speed_kmh,
        alert_contact     = excluded.alert_contact,
        auto_open_sos     = excluded.auto_open_sos,
        updated_at        = now();
end;
$$;

revoke execute on function public.save_crash_settings(
  boolean, public.crash_preset_t, numeric, int, int, boolean, int, boolean, boolean)
  from public, anon;
grant execute on function public.save_crash_settings(
  boolean, public.crash_preset_t, numeric, int, int, boolean, int, boolean, boolean)
  to authenticated;

-- ---------------------------------------------------------------------------
-- log_crash_event: record one detected crash. request_id, when given, must be
-- the caller's own request (the SOS the crash started).
-- ---------------------------------------------------------------------------
create or replace function public.log_crash_event(
  p_peak_g       numeric,
  p_stillness_ok boolean,
  p_outcome      public.crash_outcome_t,
  p_request_id   uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  eid uuid;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if p_peak_g is null or p_peak_g <= 0 or p_peak_g > 50 then
    raise exception 'The peak is more than 0 and at most 50 g.' using errcode = '22023';
  end if;
  if p_stillness_ok is null or p_outcome is null then
    raise exception 'A crash event needs a stillness flag and an outcome.' using errcode = '22023';
  end if;
  if p_request_id is not null
     and not exists (
       select 1 from public.service_requests r
        where r.id = p_request_id and r.client_id = uid
     ) then
    raise exception 'That is not your request.' using errcode = '42501';
  end if;

  insert into public.crash_events (user_id, peak_g, stillness_ok, outcome, request_id)
  values (uid, round(p_peak_g, 1), p_stillness_ok, p_outcome, p_request_id)
  returning id into eid;
  return eid;
end;
$$;

revoke execute on function public.log_crash_event(numeric, boolean, public.crash_outcome_t, uuid)
  from public, anon;
grant execute on function public.log_crash_event(numeric, boolean, public.crash_outcome_t, uuid)
  to authenticated;
