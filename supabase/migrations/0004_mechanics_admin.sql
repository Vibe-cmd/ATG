-- 0004_mechanics_admin.sql  (Phase 2)
-- Mechanic profiles, their verification documents, the admin audit log, the
-- storage buckets and the RPCs that move a mechanic through verification.
-- Nobody writes these tables directly: every change goes through an RPC, so a
-- mechanic can never edit their own `verification` and every admin action is
-- logged. Migrations are append-only: never edit this file after it has been
-- applied.

-- ---------------------------------------------------------------------------
-- admin_actions: the audit log
-- ---------------------------------------------------------------------------
create table public.admin_actions (
  id           uuid primary key default gen_random_uuid(),
  admin_id     uuid        not null references public.profiles (id),
  action       text        not null,
  target_type  text        not null,
  target_id    uuid,
  note         text,
  created_at   timestamptz not null default now()
);

create index admin_actions_created_idx on public.admin_actions (created_at desc);

alter table public.admin_actions enable row level security;

create policy admin_actions_select_admin
  on public.admin_actions for select to authenticated
  using (public.is_admin());

-- Read only for admins. Rows are written by the admin RPCs below.
revoke all on public.admin_actions from anon, authenticated;
grant select on public.admin_actions to authenticated;

-- ---------------------------------------------------------------------------
-- mechanic_profiles
-- ---------------------------------------------------------------------------
create table public.mechanic_profiles (
  user_id               uuid primary key references public.profiles (id) on delete cascade,
  workshop_name         text        not null,
  address               text,
  area                  text,
  experience_years      int         not null default 0,
  specialities          text[]      not null default '{}',
  vehicle_kinds         public.vehicle_kind_t[] not null default array['car', 'suv', 'bike']::public.vehicle_kind_t[],
  service_radius_km     numeric(4, 1) not null default 5,
  verification          public.verification_t not null default 'pending',
  reject_reason         text,
  is_online             boolean     not null default false,
  lat                   double precision,
  lng                   double precision,
  last_seen             timestamptz,
  rating_avg            numeric(2, 1) not null default 0,
  jobs_count            int         not null default 0,
  offers_fuel_delivery  boolean     not null default false,
  is_simulated          boolean     not null default false,
  photo_url             text,
  submitted_at          timestamptz not null default now(),
  verified_at           timestamptz,
  created_at            timestamptz not null default now(),
  constraint mechanic_workshop_not_blank check (length(btrim(workshop_name)) > 0),
  constraint mechanic_experience_range   check (experience_years between 0 and 60),
  constraint mechanic_radius_range       check (service_radius_km between 1 and 25),
  -- A mechanic can be online only while approved.
  constraint mechanic_online_needs_approval check (not is_online or verification = 'approved')
);

create index mechanic_profiles_verification_idx
  on public.mechanic_profiles (verification, submitted_at);

alter table public.mechanic_profiles enable row level security;

-- The owner and admins read the full row. Other users will see public fields
-- of approved, online mechanics through nearby_mechanics() in Phase 3.
create policy mechanic_profiles_select_own_or_admin
  on public.mechanic_profiles for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

revoke all on public.mechanic_profiles from anon, authenticated;
grant select on public.mechanic_profiles to authenticated;

-- ---------------------------------------------------------------------------
-- mechanic_documents
-- ---------------------------------------------------------------------------
create table public.mechanic_documents (
  id             uuid primary key default gen_random_uuid(),
  mechanic_id    uuid        not null references public.mechanic_profiles (user_id) on delete cascade,
  doc_type       public.doc_type_t not null,
  file_path      text        not null,
  review_status  public.review_status_t not null default 'pending',
  reviewed_by    uuid references public.profiles (id),
  reviewed_at    timestamptz,
  note           text,
  uploaded_at    timestamptz not null default now(),
  unique (mechanic_id, doc_type)
);

alter table public.mechanic_documents enable row level security;

create policy mechanic_documents_select_own_or_admin
  on public.mechanic_documents for select to authenticated
  using (mechanic_id = (select auth.uid()) or public.is_admin());

revoke all on public.mechanic_documents from anon, authenticated;
grant select on public.mechanic_documents to authenticated;

-- ---------------------------------------------------------------------------
-- Storage: private documents, public avatars
-- ---------------------------------------------------------------------------
-- Files live under a folder named after the owner's user id:
--   mechanic-docs/<user id>/<doc type>.<ext>
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('mechanic-docs', 'mechanic-docs', false, 5242880,
   array['image/jpeg', 'image/png', 'image/webp']),
  ('avatars', 'avatars', true, 2097152,
   array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- mechanic-docs: the owner uploads and reads their own folder; admins read all.
-- Nobody else can read, and nobody deletes.
create policy mechanic_docs_select_own_or_admin
  on storage.objects for select to authenticated
  using (
    bucket_id = 'mechanic-docs'
    and ((storage.foldername(name))[1] = (select auth.uid())::text or public.is_admin())
  );

create policy mechanic_docs_insert_own
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'mechanic-docs'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy mechanic_docs_update_own
  on storage.objects for update to authenticated
  using (
    bucket_id = 'mechanic-docs'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'mechanic-docs'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- avatars: public to read (bucket is public); each user writes only their own folder.
create policy avatars_insert_own
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy avatars_update_own
  on storage.objects for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy avatars_delete_own
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- ---------------------------------------------------------------------------
-- submit_mechanic_application: register, edit while pending, or resubmit
-- after a rejection. Adds the mechanic role to the account.
-- ---------------------------------------------------------------------------
create or replace function public.submit_mechanic_application(
  p_workshop_name        text,
  p_address              text,
  p_area                 text,
  p_experience_years     int,
  p_specialities         text[],
  p_vehicle_kinds        public.vehicle_kind_t[],
  p_service_radius_km    numeric,
  p_offers_fuel_delivery boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid      uuid := (select auth.uid());
  existing public.verification_t;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  if p_workshop_name is null or length(btrim(p_workshop_name)) < 2 then
    raise exception 'workshop name is required' using errcode = '22023';
  end if;
  if p_experience_years is null or p_experience_years not between 0 and 60 then
    raise exception 'experience must be 0 to 60 years' using errcode = '22023';
  end if;
  if p_service_radius_km is null or p_service_radius_km not between 1 and 25 then
    raise exception 'service radius must be 1 to 25 km' using errcode = '22023';
  end if;
  if p_specialities is null or cardinality(p_specialities) = 0
     or not (p_specialities <@ array['flat_tyre', 'dead_battery', 'engine_trouble',
                                     'lockout', 'towing', 'warning_light']) then
    raise exception 'choose at least one valid speciality' using errcode = '22023';
  end if;
  if p_vehicle_kinds is null or cardinality(p_vehicle_kinds) = 0 then
    raise exception 'choose at least one vehicle type' using errcode = '22023';
  end if;

  select m.verification into existing
    from public.mechanic_profiles m where m.user_id = uid for update;

  -- Approved and suspended mechanics cannot reset their own review.
  if existing in ('approved', 'suspended') then
    raise exception 'this application can no longer be changed' using errcode = '42501';
  end if;

  insert into public.mechanic_profiles as m (
    user_id, workshop_name, address, area, experience_years, specialities,
    vehicle_kinds, service_radius_km, offers_fuel_delivery
  )
  values (
    uid, btrim(p_workshop_name), nullif(btrim(p_address), ''), nullif(btrim(p_area), ''),
    p_experience_years, p_specialities, p_vehicle_kinds, p_service_radius_km,
    coalesce(p_offers_fuel_delivery, false)
  )
  on conflict (user_id) do update
    set workshop_name        = excluded.workshop_name,
        address              = excluded.address,
        area                 = excluded.area,
        experience_years     = excluded.experience_years,
        specialities         = excluded.specialities,
        vehicle_kinds        = excluded.vehicle_kinds,
        service_radius_km    = excluded.service_radius_km,
        offers_fuel_delivery = excluded.offers_fuel_delivery,
        verification         = 'pending',
        reject_reason        = null,
        submitted_at         = now();

  update public.profiles
     set roles = array_append(roles, 'mechanic'::public.role_t)
   where id = uid
     and not ('mechanic' = any (roles));
end;
$$;

revoke execute on function public.submit_mechanic_application(
  text, text, text, int, text[], public.vehicle_kind_t[], numeric, boolean)
  from public, anon;
grant execute on function public.submit_mechanic_application(
  text, text, text, int, text[], public.vehicle_kind_t[], numeric, boolean)
  to authenticated;

-- ---------------------------------------------------------------------------
-- submit_mechanic_document: record an uploaded file for review
-- ---------------------------------------------------------------------------
create or replace function public.submit_mechanic_document(
  p_doc_type  public.doc_type_t,
  p_file_path text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid      uuid := (select auth.uid());
  existing public.verification_t;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select m.verification into existing
    from public.mechanic_profiles m where m.user_id = uid;
  if existing is null then
    raise exception 'submit your details first' using errcode = '42501';
  end if;
  if existing in ('approved', 'suspended') then
    raise exception 'this application can no longer be changed' using errcode = '42501';
  end if;

  -- A document must point at the caller's own folder.
  if p_file_path is null or left(p_file_path, length(uid::text) + 1) <> uid::text || '/' then
    raise exception 'file must be in your own folder' using errcode = '42501';
  end if;

  insert into public.mechanic_documents as d (mechanic_id, doc_type, file_path)
  values (uid, p_doc_type, p_file_path)
  on conflict (mechanic_id, doc_type) do update
    set file_path     = excluded.file_path,
        review_status = 'pending',
        reviewed_by   = null,
        reviewed_at   = null,
        note          = null,
        uploaded_at   = now();
end;
$$;

revoke execute on function public.submit_mechanic_document(public.doc_type_t, text)
  from public, anon;
grant execute on function public.submit_mechanic_document(public.doc_type_t, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- admin_review_document: approve or reject one document
-- ---------------------------------------------------------------------------
create or replace function public.admin_review_document(
  p_document_id uuid,
  p_status      public.review_status_t,
  p_note        text default null
)
returns void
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
  if p_status not in ('approved', 'rejected') then
    raise exception 'a review is either approved or rejected' using errcode = '22023';
  end if;
  if p_status = 'rejected' and length(btrim(coalesce(p_note, ''))) = 0 then
    raise exception 'say why the document was rejected' using errcode = '22023';
  end if;

  update public.mechanic_documents
     set review_status = p_status,
         reviewed_by   = uid,
         reviewed_at   = now(),
         note          = nullif(btrim(p_note), '')
   where id = p_document_id;

  if not found then
    raise exception 'document not found' using errcode = 'P0002';
  end if;

  insert into public.admin_actions (admin_id, action, target_type, target_id, note)
  values (uid, 'document_' || p_status::text, 'mechanic_document', p_document_id,
          nullif(btrim(p_note), ''));
end;
$$;

revoke execute on function public.admin_review_document(uuid, public.review_status_t, text)
  from public, anon;
grant execute on function public.admin_review_document(uuid, public.review_status_t, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- admin_set_verification: approve, reject or suspend a mechanic
-- ---------------------------------------------------------------------------
create or replace function public.admin_set_verification(
  p_mechanic_id  uuid,
  p_verification public.verification_t,
  p_reason       text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid     uuid := (select auth.uid());
  cur     public.verification_t;
begin
  if uid is null or not public.is_admin() then
    raise exception 'admins only' using errcode = '42501';
  end if;
  if p_verification = 'pending' then
    raise exception 'a mechanic goes back to pending only by resubmitting' using errcode = '22023';
  end if;
  if p_verification in ('rejected', 'suspended')
     and length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'give a reason' using errcode = '22023';
  end if;

  select m.verification into cur
    from public.mechanic_profiles m where m.user_id = p_mechanic_id for update;
  if cur is null then
    raise exception 'mechanic not found' using errcode = 'P0002';
  end if;

  if p_verification = 'approved' then
    -- Government ID, trade certificate and selfie must all be approved first.
    if (
      select count(*) from public.mechanic_documents d
       where d.mechanic_id = p_mechanic_id
         and d.review_status = 'approved'
         and d.doc_type in ('govt_id', 'trade_cert', 'selfie')
    ) < 3 then
      raise exception 'approve the ID, trade certificate and selfie first'
        using errcode = '55000';
    end if;
  elsif p_verification = 'rejected' and cur <> 'pending' then
    raise exception 'only a pending application can be rejected' using errcode = '55000';
  elsif p_verification = 'suspended' and cur <> 'approved' then
    raise exception 'only an approved mechanic can be suspended' using errcode = '55000';
  end if;

  update public.mechanic_profiles
     set verification  = p_verification,
         reject_reason = case when p_verification = 'approved' then null
                              else nullif(btrim(p_reason), '') end,
         is_online     = is_online and p_verification = 'approved',
         verified_at   = case when p_verification = 'approved' then now() else verified_at end
   where user_id = p_mechanic_id;

  insert into public.admin_actions (admin_id, action, target_type, target_id, note)
  values (uid, 'verification_' || p_verification::text, 'mechanic', p_mechanic_id,
          nullif(btrim(p_reason), ''));
end;
$$;

revoke execute on function public.admin_set_verification(uuid, public.verification_t, text)
  from public, anon;
grant execute on function public.admin_set_verification(uuid, public.verification_t, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- set_mechanic_online: the online toggle. Only an approved mechanic may go online.
-- ---------------------------------------------------------------------------
create or replace function public.set_mechanic_online(
  p_online boolean,
  p_lat    double precision default null,
  p_lng    double precision default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid     uuid := (select auth.uid());
  cur     public.verification_t;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select m.verification into cur
    from public.mechanic_profiles m where m.user_id = uid for update;
  if cur is null then
    raise exception 'you are not registered as a mechanic' using errcode = '42501';
  end if;
  if p_online and cur <> 'approved' then
    raise exception 'only an approved mechanic can go online' using errcode = '42501';
  end if;

  update public.mechanic_profiles
     set is_online = p_online,
         lat       = coalesce(p_lat, lat),
         lng       = coalesce(p_lng, lng),
         last_seen = now()
   where user_id = uid;
end;
$$;

revoke execute on function public.set_mechanic_online(boolean, double precision, double precision)
  from public, anon;
grant execute on function public.set_mechanic_online(boolean, double precision, double precision)
  to authenticated;
