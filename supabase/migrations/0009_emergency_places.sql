-- 0009_emergency_places.sql  (Phase 5)
-- Emergency numbers (master data), the log of emergency calls, and the cache of
-- places (fuel stations, chargers, hospitals) pulled from OpenStreetMap.
--
-- Nobody writes these tables from the app:
--   emergency_numbers  changed by an admin through admin_set_emergency_number
--   emergency_events   written only by log_emergency_event
--   places_cache       filled by tools/fetch_pune_places.dart (seed file)
-- Migrations are append-only: never edit this file after it has been applied.

-- 112 is the single emergency number; it is none of the four services, so it
-- needs a kind of its own. The value is only used from the app and tests, never
-- in this file, because a new enum value cannot be used in the transaction that
-- adds it.
alter type public.emergency_kind_t add value if not exists 'general';

-- ---------------------------------------------------------------------------
-- emergency_numbers: what the Emergency screen dials
-- `kind` is plain text, not the enum: the master data can name 112 as
-- 'general' in this same file. The app maps each kind to the enum when it logs.
-- ---------------------------------------------------------------------------
create table public.emergency_numbers (
  id          uuid primary key default gen_random_uuid(),
  kind        text        not null,
  label       text        not null,
  number      text        not null,
  region      text        not null default 'Maharashtra',
  sort_order  int         not null default 0,
  updated_at  timestamptz not null default now(),
  constraint emergency_numbers_kind_known  check (kind in ('general', 'ambulance', 'police', 'fire', 'highway_helpline')),
  constraint emergency_numbers_kind_unique unique (kind),
  constraint emergency_numbers_label_set   check (btrim(label) <> ''),
  constraint emergency_numbers_number_form check (number ~ '^[0-9]{3,5}$')
);

alter table public.emergency_numbers enable row level security;

create policy emergency_numbers_select_signed_in
  on public.emergency_numbers for select to authenticated
  using (true);

revoke all on public.emergency_numbers from anon, authenticated;
grant select on public.emergency_numbers to authenticated;

-- Confirm these for Maharashtra before the demo (DESIGN.md section 3).
insert into public.emergency_numbers (kind, label, number, region, sort_order) values
  ('general',          'Emergency (police, fire, ambulance)', '112',  'India',       1),
  ('ambulance',        'Ambulance',                           '108',  'Maharashtra', 2),
  ('police',           'Police',                              '100',  'India',       3),
  ('fire',             'Fire brigade',                        '101',  'India',       4),
  ('highway_helpline', 'Highway helpline (NHAI)',             '1033', 'India',       5);

-- ---------------------------------------------------------------------------
-- admin_set_emergency_number: an admin edits one row, and it is logged
-- ---------------------------------------------------------------------------
create or replace function public.admin_set_emergency_number(
  p_kind   text,
  p_label  text,
  p_number text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid     uuid := (select auth.uid());
  label_  text := btrim(coalesce(p_label, ''));
  number_ text := btrim(coalesce(p_number, ''));
  rid     uuid;
begin
  if uid is null or not public.is_admin() then
    raise exception 'admins only' using errcode = '42501';
  end if;
  if char_length(label_) not between 1 and 60 then
    raise exception 'A label is 1 to 60 characters.' using errcode = '22023';
  end if;
  if number_ !~ '^[0-9]{3,5}$' then
    raise exception 'A number is 3 to 5 digits.' using errcode = '22023';
  end if;

  update public.emergency_numbers
     set label = label_, number = number_, updated_at = now()
   where kind = p_kind
  returning id into rid;
  if rid is null then
    raise exception 'That emergency number does not exist.' using errcode = 'P0002';
  end if;

  insert into public.admin_actions (admin_id, action, target_type, target_id, note)
  values (uid, 'emergency_number_set', 'emergency_number', rid, p_kind || ' = ' || number_);
end;
$$;

revoke execute on function public.admin_set_emergency_number(text, text, text) from public, anon;
grant  execute on function public.admin_set_emergency_number(text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- emergency_events: one row each time someone taps an emergency tile
-- (and, in Phase 6, when a crash starts an SOS). Position is optional: the tile
-- must work with no location.
-- ---------------------------------------------------------------------------
create table public.emergency_events (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  kind        public.emergency_kind_t not null,
  source      public.source_t         not null default 'manual',
  lat         double precision,
  lng         double precision,
  created_at  timestamptz not null default now(),
  constraint emergency_events_position check (
    (lat is null and lng is null)
    or (lat between -90 and 90 and lng between -180 and 180)
  )
);

create index emergency_events_user_idx on public.emergency_events (user_id, created_at desc);

alter table public.emergency_events enable row level security;

create policy emergency_events_select_own
  on public.emergency_events for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

revoke all on public.emergency_events from anon, authenticated;
grant select on public.emergency_events to authenticated;

create or replace function public.log_emergency_event(
  p_kind   public.emergency_kind_t,
  p_lat    double precision default null,
  p_lng    double precision default null,
  p_source public.source_t default 'manual'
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
  if (p_lat is null) <> (p_lng is null)
     or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'that position is not on the map' using errcode = '22023';
  end if;

  insert into public.emergency_events (user_id, kind, source, lat, lng)
  values (uid, p_kind, coalesce(p_source, 'manual'), p_lat, p_lng)
  returning id into eid;
  return eid;
end;
$$;

revoke execute on function public.log_emergency_event(public.emergency_kind_t, double precision, double precision, public.source_t)
  from public, anon;
grant  execute on function public.log_emergency_event(public.emergency_kind_t, double precision, double precision, public.source_t)
  to authenticated;

-- ---------------------------------------------------------------------------
-- places_cache: fuel stations, chargers and hospitals from OpenStreetMap
-- (Overpass). The app reads its bundled copy of the same data
-- (assets/data/pune_places.json) so it works offline; this table is the shared
-- copy, refreshed by tools/fetch_pune_places.dart. Data (c) OpenStreetMap
-- contributors, ODbL.
-- ---------------------------------------------------------------------------
create table public.places_cache (
  osm_id      text primary key,
  kind        text             not null,
  name        text             not null,
  brand       text,
  lat         double precision not null,
  lng         double precision not null,
  tags        jsonb            not null default '{}'::jsonb,
  fetched_at  timestamptz      not null default now(),
  constraint places_cache_kind_known check (kind in ('fuel', 'charging', 'hospital')),
  constraint places_cache_lat_range  check (lat between -90 and 90),
  constraint places_cache_lng_range  check (lng between -180 and 180)
);

create index places_cache_kind_idx on public.places_cache (kind);

alter table public.places_cache enable row level security;

create policy places_cache_select_signed_in
  on public.places_cache for select to authenticated
  using (true);

revoke all on public.places_cache from anon, authenticated;
grant select on public.places_cache to authenticated;
