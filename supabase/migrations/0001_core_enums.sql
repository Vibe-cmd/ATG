-- 0001_core_enums.sql  (Phase 1)
-- All enums used by the schema (DESIGN.md section 6) and the connection check.
-- Migrations are append-only: never edit this file after it has been applied.

create type public.role_t            as enum ('client', 'mechanic', 'admin');
create type public.verification_t    as enum ('pending', 'approved', 'rejected', 'suspended');
create type public.vehicle_kind_t    as enum ('car', 'suv', 'bike', 'ev');
create type public.fuel_t            as enum ('petrol', 'diesel', 'cng', 'ev', 'hybrid');
create type public.request_kind_t    as enum ('sos', 'booking', 'fuel_delivery');
create type public.problem_t         as enum ('flat_tyre', 'dead_battery', 'wont_start', 'engine_trouble', 'out_of_fuel', 'accident', 'lockout', 'towing', 'warning_light', 'other');
create type public.request_status_t  as enum ('searching', 'accepted', 'en_route', 'arrived', 'in_service', 'completed', 'cancelled', 'expired');
create type public.candidate_resp_t  as enum ('pending', 'accepted', 'declined', 'expired');
create type public.quote_status_t    as enum ('proposed', 'accepted', 'rejected');
create type public.pay_method_t      as enum ('upi', 'card', 'cash');
create type public.doc_type_t        as enum ('trade_cert', 'govt_id', 'selfie', 'workshop_licence');
create type public.review_status_t   as enum ('pending', 'approved', 'rejected');
create type public.emergency_kind_t  as enum ('ambulance', 'police', 'fire', 'highway_helpline', 'towing', 'crash');
create type public.source_t          as enum ('manual', 'crash_detect');
create type public.crash_outcome_t   as enum ('cancelled', 'sos_sent', 'test');
create type public.sms_kind_t        as enum ('otp', 'alert', 'receipt', 'info');
create type public.crash_preset_t    as enum ('low', 'medium', 'high', 'custom', 'demo');

-- Connection check. Callable without signing in, so the Demo menu can prove
-- the app reaches the project before anyone has an account.
create or replace function public.ping()
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object('ok', true, 'server_time', now());
$$;

grant execute on function public.ping() to anon, authenticated;
