-- 0002_profiles_auth.sql  (Phase 1)
-- profiles, the sign-up trigger, role switch RPC and the simulated SMS inbox.
-- RLS is on for every table from the start.

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------
-- No foreign key to auth.users: simulated mechanics exist without a login.
-- For real sign-ups the id equals the auth user id (set by the trigger below).
create table public.profiles (
  id                      uuid primary key,
  full_name               text        not null default '',
  phone                   text,
  phone_verified          boolean     not null default false,
  email                   text,
  photo_url               text,
  roles                   public.role_t[] not null default array['client']::public.role_t[],
  active_role             public.role_t   not null default 'client',
  emergency_contact_name  text,
  emergency_contact_phone text,
  language                text        not null default 'en',
  created_at              timestamptz not null default now(),
  constraint profiles_roles_not_empty       check (cardinality(roles) > 0),
  constraint profiles_active_role_in_roles  check (active_role = any (roles))
);

create unique index profiles_email_key
  on public.profiles (lower(email)) where email is not null;

-- ---------------------------------------------------------------------------
-- is_admin(): used by policies. SECURITY DEFINER so the policy on profiles can
-- ask about profiles without recursing into itself.
-- ---------------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and 'admin' = any (p.roles)
  );
$$;

revoke execute on function public.is_admin() from public, anon;
grant  execute on function public.is_admin() to authenticated;

-- ---------------------------------------------------------------------------
-- Sign-up trigger: every new auth user gets a client profile.
-- Roles are never read from user-supplied metadata.
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, full_name, phone)
  values (
    new.id,
    new.email,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), ''),
    nullif(trim(new.raw_user_meta_data ->> 'phone'), '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- profiles: RLS and column-level grants
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;

create policy profiles_select_own_or_admin
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or public.is_admin());

create policy profiles_update_own
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Users may edit their own details but never roles or active_role (those change
-- only through set_active_role and, later, admin RPCs). There is no insert or
-- delete policy: rows are created by the trigger only.
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (full_name, phone, phone_verified, photo_url,
              emergency_contact_name, emergency_contact_phone, language)
  on public.profiles to authenticated;

-- ---------------------------------------------------------------------------
-- set_active_role: the role switch. Refuses a role the user does not hold.
-- ---------------------------------------------------------------------------
create or replace function public.set_active_role(new_role public.role_t)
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

  update public.profiles
     set active_role = new_role
   where id = uid
     and new_role = any (roles);

  if not found then
    raise exception 'role not available for this account' using errcode = '42501';
  end if;
end;
$$;

revoke execute on function public.set_active_role(public.role_t) from public, anon;
grant  execute on function public.set_active_role(public.role_t) to authenticated;

-- ---------------------------------------------------------------------------
-- sms_outbox: the simulated SMS inbox
-- ---------------------------------------------------------------------------
create table public.sms_outbox (
  id          uuid primary key default gen_random_uuid(),
  to_user_id  uuid        not null references public.profiles (id) on delete cascade,
  to_phone    text,
  body        text        not null,
  kind        public.sms_kind_t not null default 'info',
  read        boolean     not null default false,
  created_at  timestamptz not null default now()
);

create index sms_outbox_user_created_idx
  on public.sms_outbox (to_user_id, created_at desc);

alter table public.sms_outbox enable row level security;

create policy sms_select_own_or_admin
  on public.sms_outbox for select to authenticated
  using (to_user_id = (select auth.uid()) or public.is_admin());

create policy sms_insert_own
  on public.sms_outbox for insert to authenticated
  with check (to_user_id = (select auth.uid()));

create policy sms_update_own
  on public.sms_outbox for update to authenticated
  using (to_user_id = (select auth.uid()))
  with check (to_user_id = (select auth.uid()));

-- A user may add messages for themselves and mark them read. Nothing else.
revoke all on public.sms_outbox from anon, authenticated;
grant select, insert on public.sms_outbox to authenticated;
grant update (read)  on public.sms_outbox to authenticated;

-- Realtime: the inbox toast listens for new rows.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.sms_outbox;
  end if;
end;
$$;
