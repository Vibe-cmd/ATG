-- demo_accounts.sql: the four fictional demo accounts, ready for the Director.
--
-- WHEN: once, after migration 0013 is applied and after each demo account has
-- signed in once from the Demo Director (Demo menu > Demo accounts > Sign in;
-- it creates the account the first time, using DEMO_PASSWORD from env/dev.json).
-- Run it in the Supabase SQL editor. It is safe to run again.
--
-- It does not create logins and holds no password. It only:
--   * verifies the phone numbers (there is no real OTP in the demo),
--   * gives each account its roles,
--   * registers each account in demo_registry so Reset can find it,
--   * gives demo_client two fictional vehicles and a trusted contact,
--   * gives demo_mechanic an approved profile in Baner, so the second phone has
--     a workshop to work from.
--
-- Everything here is fictional: handles, phones (+91 90000 0010x) and plates.
-- Accounts are found by email local part, so a custom DEMO_EMAIL_DOMAIN works.

do $$
declare
  c uuid; m uuid; a uuid; p uuid;
begin
  select id into c from public.profiles where lower(email) like 'demo\_client@%' escape '\';
  select id into m from public.profiles where lower(email) like 'demo\_mechanic@%' escape '\';
  select id into a from public.profiles where lower(email) like 'demo\_admin@%' escape '\';
  select id into p from public.profiles where lower(email) like 'demo\_presenter@%' escape '\';

  if c is null or m is null or a is null or p is null then
    raise exception
      'Sign in once as each demo account from the Demo Director first (missing: %).',
      concat_ws(', ',
        case when c is null then 'demo_client' end,
        case when m is null then 'demo_mechanic' end,
        case when a is null then 'demo_admin' end,
        case when p is null then 'demo_presenter' end);
  end if;

  -- Names, phones, roles. The presenter is a client and an admin; the mechanic
  -- role comes from scene 5 (and Reset takes it away again).
  update public.profiles set
    full_name = 'Demo Client', phone = '+919000000101', phone_verified = true,
    roles = array['client']::public.role_t[], active_role = 'client',
    emergency_contact_name = 'Demo Contact', emergency_contact_phone = '+919000000199'
  where id = c;

  update public.profiles set
    full_name = 'Demo Mechanic', phone = '+919000000102', phone_verified = true,
    roles = array['client', 'mechanic']::public.role_t[], active_role = 'mechanic'
  where id = m;

  update public.profiles set
    full_name = 'Demo Admin', phone = '+919000000103', phone_verified = true,
    roles = array['client', 'admin']::public.role_t[], active_role = 'admin'
  where id = a;

  update public.profiles set
    full_name = 'Demo Presenter', phone = '+919000000104', phone_verified = true,
    roles = array['client', 'admin']::public.role_t[], active_role = 'client',
    emergency_contact_name = 'Demo Contact', emergency_contact_phone = '+919000000199'
  where id = p;

  -- The mechanic: approved, online, in Baner, with a baseline for Reset.
  insert into public.mechanic_profiles (
    user_id, workshop_name, address, area, experience_years, specialities,
    vehicle_kinds, service_radius_km, verification, verified_at, is_online,
    lat, lng, last_seen, rating_avg, jobs_count, offers_fuel_delivery, is_simulated
  ) values (
    m, 'Demo Garage', 'Baner Road, Pune', 'Baner', 8,
    array['Battery', 'Tyres', 'Engine'],
    array['car', 'suv', 'bike']::public.vehicle_kind_t[], 8, 'approved', now(), true,
    18.5590, 73.7868, now(), 4.6, 120, true, false
  )
  on conflict (user_id) do update set
    workshop_name = excluded.workshop_name, area = excluded.area,
    verification = 'approved', verified_at = now(), is_online = true,
    lat = excluded.lat, lng = excluded.lng, last_seen = now(),
    rating_avg = excluded.rating_avg, jobs_count = excluded.jobs_count,
    offers_fuel_delivery = true, is_simulated = false;

  -- Two fictional vehicles for the driver (one default). Plates are made up.
  if not exists (select 1 from public.vehicles where owner_id = c) then
    insert into public.vehicles (owner_id, kind, make, model, year, fuel, reg_number, color, is_default)
    values
      (c, 'car', 'Maruti Suzuki', 'Swift', 2019, 'petrol', 'MH 12 DM 0101', 'White', true),
      (c, 'bike', 'Honda', 'Activa', 2021, 'petrol', 'MH 12 DM 0102', 'Grey', false);
  end if;

  -- Reset needs to know these accounts. The mechanic's baseline is what Reset
  -- restores its rating and job count to.
  insert into public.demo_registry (user_id, who, base_rating, base_jobs) values
    (c, 'client', null, null),
    (m, 'mechanic', 4.6, 120),
    (a, 'admin', null, null),
    (p, 'presenter', null, null)
  on conflict (user_id) do update set
    who = excluded.who, base_rating = excluded.base_rating, base_jobs = excluded.base_jobs;

  raise notice 'Demo accounts ready: client %, mechanic %, admin %, presenter %.', c, m, a, p;
end $$;
