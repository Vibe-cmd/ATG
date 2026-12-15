-- 0005_nearby.sql  (Phase 3)
-- Distance and the ranked list of nearby mechanics.
--   haversine_km          great-circle distance, the same formula as lib/core/utils/geo.dart
--   nearby_mechanics      what the client's map shows: public card fields only
--   _eligible_mechanics   internal ranking used by nearby_mechanics and create_request
-- Mechanics are read through these functions, never from the table: clients
-- have no select policy on mechanic_profiles (D-020).
-- Migrations are append-only: never edit this file after it has been applied.

-- ---------------------------------------------------------------------------
-- haversine_km
-- ---------------------------------------------------------------------------
create or replace function public.haversine_km(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision
)
returns double precision
language sql
immutable
parallel safe
set search_path = ''
as $$
  select 2 * 6371.0088 * asin(least(1, sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2)
    + cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)
  )));
$$;

revoke execute on function public.haversine_km(double precision, double precision, double precision, double precision)
  from public, anon;
grant execute on function public.haversine_km(double precision, double precision, double precision, double precision)
  to authenticated;

-- ---------------------------------------------------------------------------
-- problem_matches: does a mechanic's speciality list answer this problem?
-- The mechanic specialities are flat_tyre, dead_battery, engine_trouble,
-- lockout, towing and warning_light. Problems with no speciality of their own
-- map to the nearest one: a car that will not start is a battery or engine
-- problem, an accident needs towing, and out of fuel needs fuel delivery.
-- `other` (or no problem) matches everyone.
-- ---------------------------------------------------------------------------
create or replace function public.problem_matches(
  p_problem     public.problem_t,
  p_specialities text[],
  p_offers_fuel  boolean
)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when p_problem is null or p_problem = 'other' then true
    when p_problem = 'wont_start'  then p_specialities && array['dead_battery', 'engine_trouble']
    when p_problem = 'accident'    then 'towing' = any (p_specialities)
    when p_problem = 'out_of_fuel' then coalesce(p_offers_fuel, false)
    else p_problem::text = any (p_specialities)
  end;
$$;

revoke execute on function public.problem_matches(public.problem_t, text[], boolean)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- mechanic_response_speed: 0 to 1, how quickly a mechanic answers cards.
-- There is no history yet, so everyone starts at 0.5. Migration 0006 replaces
-- this with the real figure once request_candidates exists.
-- ---------------------------------------------------------------------------
create or replace function public.mechanic_response_speed(p_mechanic_id uuid)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select 0.5::numeric;
$$;

revoke execute on function public.mechanic_response_speed(uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- _eligible_mechanics: approved, online mechanics inside the radius, scored.
--   score = 0.45 proximity + 0.25 rating + 0.20 speciality + 0.10 response speed
--   proximity = max(0, 1 - distance / radius); rating = rating_avg / 5, with
--   0.7 for a mechanic who has no jobs yet; speciality is 1 or 0.
-- The weights are the same constants as lib/features/mechanics/domain/ranking.dart.
-- `p_exclude` keeps a person who is also a mechanic out of their own results.
-- ---------------------------------------------------------------------------
create or replace function public._eligible_mechanics(
  p_lat       double precision,
  p_lng       double precision,
  p_radius_km numeric,
  p_problem   public.problem_t,
  p_exclude   uuid
)
returns table (
  user_id              uuid,
  full_name            text,
  workshop_name        text,
  area                 text,
  photo_url            text,
  phone                text,
  specialities         text[],
  experience_years     int,
  rating_avg           numeric,
  jobs_count           int,
  offers_fuel_delivery boolean,
  lat                  double precision,
  lng                  double precision,
  distance_km          numeric,
  speciality_match     boolean,
  response_speed       numeric,
  score                numeric,
  is_simulated         boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  with base as (
    select m.user_id, p.full_name, m.workshop_name, m.area, m.photo_url, p.phone,
           m.specialities, m.experience_years, m.rating_avg, m.jobs_count,
           m.offers_fuel_delivery, m.lat, m.lng, m.is_simulated,
           public.haversine_km(p_lat, p_lng, m.lat, m.lng) as d,
           public.problem_matches(p_problem, m.specialities, m.offers_fuel_delivery) as matched,
           public.mechanic_response_speed(m.user_id) as speed
      from public.mechanic_profiles m
      join public.profiles p on p.id = m.user_id
     where m.verification = 'approved'
       and m.is_online
       and m.lat is not null
       and m.lng is not null
       and m.user_id is distinct from p_exclude
  )
  select b.user_id, b.full_name, b.workshop_name, b.area, b.photo_url, b.phone,
         b.specialities, b.experience_years, b.rating_avg, b.jobs_count,
         b.offers_fuel_delivery, b.lat, b.lng,
         round(b.d::numeric, 4),
         b.matched,
         round(b.speed, 4),
         round(
           0.45 * greatest(0, 1 - b.d::numeric / p_radius_km)
           + 0.25 * case when b.jobs_count = 0 then 0.7 else least(b.rating_avg, 5) / 5 end
           + 0.20 * case when b.matched then 1 else 0 end
           + 0.10 * b.speed,
           4),
         b.is_simulated
    from base b
   where b.d <= p_radius_km
   order by 17 desc, 14 asc;
$$;

revoke execute on function public._eligible_mechanics(double precision, double precision, numeric, public.problem_t, uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- nearby_mechanics: the client's map and list
-- ---------------------------------------------------------------------------
create or replace function public.nearby_mechanics(
  p_lat       double precision,
  p_lng       double precision,
  p_radius_km numeric default 5,
  p_problem   public.problem_t default null
)
returns table (
  user_id              uuid,
  full_name            text,
  workshop_name        text,
  area                 text,
  photo_url            text,
  phone                text,
  specialities         text[],
  experience_years     int,
  rating_avg           numeric,
  jobs_count           int,
  offers_fuel_delivery boolean,
  lat                  double precision,
  lng                  double precision,
  distance_km          numeric,
  speciality_match     boolean,
  response_speed       numeric,
  score                numeric
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'that position is not on the map' using errcode = '22023';
  end if;
  if p_radius_km is null or p_radius_km <= 0 or p_radius_km > 25 then
    raise exception 'search radius must be above 0 and at most 25 km' using errcode = '22023';
  end if;

  return query
  select e.user_id, e.full_name, e.workshop_name, e.area, e.photo_url, e.phone,
         e.specialities, e.experience_years, e.rating_avg, e.jobs_count,
         e.offers_fuel_delivery, e.lat, e.lng, e.distance_km, e.speciality_match,
         e.response_speed, e.score
    from public._eligible_mechanics(p_lat, p_lng, p_radius_km, p_problem, (select auth.uid())) e;
end;
$$;

revoke execute on function public.nearby_mechanics(double precision, double precision, numeric, public.problem_t)
  from public, anon;
grant execute on function public.nearby_mechanics(double precision, double precision, numeric, public.problem_t)
  to authenticated;
