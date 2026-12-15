-- pune_seed.sql  (Phase 3)
-- Simulated Pune mechanics and the mockup characters, so the map has people on it.
-- Run in the Supabase SQL editor after migrations 0001 to 0006. Safe to run again:
-- it refreshes the same rows and puts every simulated mechanic back online, so run
-- it before a demo.
--
-- Everything here is fictional: names, workshops, phone numbers (the +91 90000 000nn
-- range is invented) and the plate. Simulated mechanics have no login; their
-- profile ids are fixed so the seed can be repeated. In the demo profile the app
-- never dials a number.
--
-- Positions: 14 mechanics, one per area of pune_areas.dart, placed on or next to a
-- main road of that locality. Every point was reverse-geocoded against
-- OpenStreetMap; the three characters from mockup B sit around Baner Road, the
-- default demo position (Rahul 1.9 km, Imran 2.3 km, Suresh 4.5 km away), and no
-- other mechanic is within 5 km of it, so "3 verified nearby" holds there.
-- Three mechanics offer fuel delivery: Suresh Kale, Farhan Sayyed, Omkar Kulkarni.
-- "Shivaji Nagar Garage" is only the workshop's name: Rahul Patil works from Aundh,
-- next to Baner Road, so the scene one request finds him first.

begin;

-- People -------------------------------------------------------------------
insert into public.profiles (id, full_name, phone, phone_verified, roles, active_role, language) values
  ('a1ce0000-0000-4000-8000-000000000001', 'Rahul Patil', '+91 90000 00001', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000002', 'Imran Shaikh', '+91 90000 00002', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000003', 'Suresh Kale', '+91 90000 00003', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000004', 'Anil Deshmukh', '+91 90000 00004', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000005', 'Mahesh Jadhav', '+91 90000 00005', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000006', 'Sachin More', '+91 90000 00006', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000007', 'Pravin Gaikwad', '+91 90000 00007', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000008', 'Farhan Sayyed', '+91 90000 00008', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000009', 'Vikas Bhosale', '+91 90000 00009', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000010', 'Ramesh Pawar', '+91 90000 00010', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000011', 'Nitin Chavan', '+91 90000 00011', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000012', 'Omkar Kulkarni', '+91 90000 00012', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000013', 'Dinesh Thorat', '+91 90000 00013', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-000000000014', 'Yogesh Kamble', '+91 90000 00014', true, array['client','mechanic']::public.role_t[], 'mechanic', 'en'),
  ('a1ce0000-0000-4000-8000-0000000000c1', 'Aarav Kulkarni', '+91 90000 00100', true, array['client']::public.role_t[], 'client', 'en')
on conflict (id) do update
  set full_name = excluded.full_name,
      phone = excluded.phone,
      phone_verified = excluded.phone_verified;

-- Mechanics ----------------------------------------------------------------
insert into public.mechanic_profiles
  (user_id, workshop_name, address, area, experience_years, specialities, service_radius_km,
   verification, is_online, lat, lng, last_seen, rating_avg, jobs_count,
   offers_fuel_delivery, is_simulated, verified_at)
values
  ('a1ce0000-0000-4000-8000-000000000001', 'Shivaji Nagar Garage', 'Aundh, Pune', 'Aundh', 9, array['flat_tyre', 'dead_battery', 'warning_light'], 8,
   'approved', true, 18.5612, 73.8045, now(), 4.9, 142, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000002', 'Imran Auto Works', 'Baner, Pune', 'Baner', 7, array['flat_tyre', 'engine_trouble', 'towing'], 8,
   'approved', true, 18.564, 73.766, now(), 4.7, 86, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000003', 'Suresh Motors', 'Wakad, Pune', 'Wakad', 12, array['flat_tyre', 'dead_battery', 'engine_trouble'], 8,
   'approved', true, 18.5924, 73.7616, now(), 4.8, 64, true, true, now()),
  ('a1ce0000-0000-4000-8000-000000000004', 'Deccan Auto Clinic', 'Deccan, Pune', 'Deccan', 15, array['flat_tyre', 'dead_battery', 'engine_trouble', 'warning_light'], 8,
   'approved', true, 18.516, 73.841, now(), 4.6, 210, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000005', 'Shivajinagar Tyre Hub', 'Shivajinagar, Pune', 'Shivajinagar', 6, array['flat_tyre', 'lockout'], 8,
   'approved', true, 18.532, 73.849, now(), 4.4, 58, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000006', 'Kothrud Wheels', 'Kothrud, Pune', 'Kothrud', 8, array['flat_tyre', 'dead_battery', 'towing'], 8,
   'approved', true, 18.5073, 73.8057, now(), 4.5, 97, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000007', 'Viman Nagar Motors', 'Viman Nagar, Pune', 'Viman Nagar', 10, array['engine_trouble', 'warning_light', 'dead_battery'], 8,
   'approved', true, 18.568, 73.914, now(), 4.6, 133, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000008', 'Kharadi Car Care', 'Kharadi, Pune', 'Kharadi', 5, array['flat_tyre', 'dead_battery', 'lockout'], 8,
   'approved', true, 18.5515, 73.9348, now(), 4.3, 41, true, true, now()),
  ('a1ce0000-0000-4000-8000-000000000009', 'Hadapsar Garage', 'Hadapsar, Pune', 'Hadapsar', 11, array['flat_tyre', 'engine_trouble', 'towing'], 8,
   'approved', true, 18.4995, 73.9405, now(), 4.5, 118, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000010', 'Swargate Service Point', 'Swargate, Pune', 'Swargate', 14, array['flat_tyre', 'dead_battery', 'towing', 'lockout'], 8,
   'approved', true, 18.502, 73.864, now(), 4.2, 176, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000011', 'Katraj Auto Fix', 'Katraj, Pune', 'Katraj', 4, array['flat_tyre', 'dead_battery'], 8,
   'approved', true, 18.458, 73.867, now(), 4.1, 29, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000012', 'Hinjewadi Roadside', 'Hinjewadi, Pune', 'Hinjewadi', 6, array['dead_battery', 'engine_trouble', 'warning_light'], 8,
   'approved', true, 18.591, 73.739, now(), 4.6, 72, true, true, now()),
  ('a1ce0000-0000-4000-8000-000000000013', 'Pimpri Motor Works', 'Pimpri, Pune', 'Pimpri', 13, array['flat_tyre', 'engine_trouble', 'towing'], 8,
   'approved', true, 18.6279, 73.8009, now(), 4.4, 154, false, true, now()),
  ('a1ce0000-0000-4000-8000-000000000014', 'Koregaon Park Garage', 'Koregaon Park, Pune', 'Koregaon Park', 9, array['dead_battery', 'warning_light', 'lockout'], 8,
   'approved', true, 18.5362, 73.894, now(), 4.7, 101, false, true, now())
on conflict (user_id) do update
  set workshop_name = excluded.workshop_name,
      address = excluded.address,
      area = excluded.area,
      experience_years = excluded.experience_years,
      specialities = excluded.specialities,
      service_radius_km = excluded.service_radius_km,
      verification = 'approved',
      reject_reason = null,
      is_online = true,
      lat = excluded.lat,
      lng = excluded.lng,
      last_seen = now(),
      rating_avg = excluded.rating_avg,
      jobs_count = excluded.jobs_count,
      offers_fuel_delivery = excluded.offers_fuel_delivery,
      is_simulated = true;

-- The mockup client's car -------------------------------------------------------
insert into public.vehicles (owner_id, kind, make, model, year, fuel, reg_number, color)
select 'a1ce0000-0000-4000-8000-0000000000c1', 'car', 'Maruti Suzuki', 'Swift', 2019, 'petrol', 'MH12 AB 4521', 'White'
 where not exists (select 1 from public.vehicles v where v.owner_id = 'a1ce0000-0000-4000-8000-0000000000c1');

commit;
