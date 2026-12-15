-- 0003_vehicles.sql  (Phase 2)
-- The garage: vehicles with insurance, PUC and service dates (the "digital
-- glovebox"). One default vehicle per owner, kept by triggers and one RPC.
-- Migrations are append-only: never edit this file after it has been applied.

-- ---------------------------------------------------------------------------
-- vehicles
-- ---------------------------------------------------------------------------
create table public.vehicles (
  id                uuid primary key default gen_random_uuid(),
  owner_id          uuid        not null references public.profiles (id) on delete cascade,
  kind              public.vehicle_kind_t not null default 'car',
  make              text        not null,
  model             text        not null,
  year              int,
  fuel              public.fuel_t not null default 'petrol',
  reg_number        text        not null,
  color             text,
  is_default        boolean     not null default false,
  insurance_expiry  date,
  puc_expiry        date,
  service_due_date  date,
  created_at        timestamptz not null default now(),
  constraint vehicles_make_not_blank  check (length(btrim(make)) > 0),
  constraint vehicles_model_not_blank check (length(btrim(model)) > 0),
  constraint vehicles_reg_not_blank   check (length(btrim(reg_number)) > 0),
  constraint vehicles_year_range      check (year is null or year between 1980 and 2100)
);

create index vehicles_owner_idx on public.vehicles (owner_id, created_at);

-- One default per owner, and no duplicate registration numbers per owner.
create unique index vehicles_one_default_per_owner
  on public.vehicles (owner_id) where is_default;
create unique index vehicles_owner_reg_key
  on public.vehicles (owner_id, upper(regexp_replace(reg_number, '\s+', '', 'g')));

-- ---------------------------------------------------------------------------
-- Default-vehicle rules (SECURITY DEFINER: users have no grant on is_default)
-- ---------------------------------------------------------------------------
-- Before insert: the owner's first vehicle becomes the default. The registration
-- number is stored upper-case with single spaces.
create or replace function public.vehicles_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.reg_number := upper(regexp_replace(btrim(new.reg_number), '\s+', ' ', 'g'));
  new.make       := btrim(new.make);
  new.model      := btrim(new.model);
  new.is_default := not exists (
    select 1 from public.vehicles v where v.owner_id = new.owner_id
  );
  return new;
end;
$$;

create or replace function public.vehicles_before_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.reg_number := upper(regexp_replace(btrim(new.reg_number), '\s+', ' ', 'g'));
  new.make       := btrim(new.make);
  new.model      := btrim(new.model);
  -- Users cannot update owner_id or is_default (no column grant); only
  -- set_default_vehicle() moves the default flag.
  return new;
end;
$$;

-- After delete of the default vehicle, the oldest remaining one takes over.
create or replace function public.vehicles_after_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.is_default then
    update public.vehicles
       set is_default = true
     where id = (
       select v.id from public.vehicles v
        where v.owner_id = old.owner_id
        order by v.created_at, v.id
        limit 1
     );
  end if;
  return null;
end;
$$;

revoke execute on function public.vehicles_before_insert() from public, anon, authenticated;
revoke execute on function public.vehicles_before_update() from public, anon, authenticated;
revoke execute on function public.vehicles_after_delete()  from public, anon, authenticated;

create trigger vehicles_before_insert_trg
  before insert on public.vehicles
  for each row execute function public.vehicles_before_insert();

create trigger vehicles_before_update_trg
  before update on public.vehicles
  for each row execute function public.vehicles_before_update();

create trigger vehicles_after_delete_trg
  after delete on public.vehicles
  for each row execute function public.vehicles_after_delete();

-- ---------------------------------------------------------------------------
-- set_default_vehicle: the only way to move the default flag
-- ---------------------------------------------------------------------------
create or replace function public.set_default_vehicle(p_vehicle_id uuid)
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

  if not exists (
    select 1 from public.vehicles v where v.id = p_vehicle_id and v.owner_id = uid
  ) then
    raise exception 'vehicle not found' using errcode = '42501';
  end if;

  -- Two statements: the unique index on the default flag is checked per row.
  update public.vehicles set is_default = false
   where owner_id = uid and is_default and id <> p_vehicle_id;
  update public.vehicles set is_default = true
   where id = p_vehicle_id and owner_id = uid;
end;
$$;

revoke execute on function public.set_default_vehicle(uuid) from public, anon;
grant  execute on function public.set_default_vehicle(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- RLS and grants
-- ---------------------------------------------------------------------------
-- Owner reads and writes their own vehicles. The assigned mechanic of an
-- active request gets read access in Phase 4, once requests exist.
alter table public.vehicles enable row level security;

create policy vehicles_select_own
  on public.vehicles for select to authenticated
  using (owner_id = (select auth.uid()));

create policy vehicles_insert_own
  on public.vehicles for insert to authenticated
  with check (owner_id = (select auth.uid()));

create policy vehicles_update_own
  on public.vehicles for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy vehicles_delete_own
  on public.vehicles for delete to authenticated
  using (owner_id = (select auth.uid()));

revoke all on public.vehicles from anon, authenticated;
grant select, delete on public.vehicles to authenticated;
grant insert (owner_id, kind, make, model, year, fuel, reg_number, color,
              insurance_expiry, puc_expiry, service_due_date)
  on public.vehicles to authenticated;
grant update (kind, make, model, year, fuel, reg_number, color,
              insurance_expiry, puc_expiry, service_due_date)
  on public.vehicles to authenticated;
