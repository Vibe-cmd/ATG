-- 0007_messages_job.sql  (Phase 4)
-- The live job: chat between the two parties, the start code check, and the
-- mechanic's last known position.
--
--   messages           readable by the client and the assigned mechanic (and an
--                      admin); written only through send_message(), and only
--                      while the job is active. mark_messages_read() sets the
--                      read ticks.
--   verify_start_otp   the assigned mechanic enters the code the client reads
--                      out; five wrong codes lock the job for a minute.
--   save_mechanic_position  the app saves the mechanic's last point every 15 s
--                      while a job is running (live movement itself travels on
--                      a Realtime broadcast channel, not through the database).
--
-- Nobody writes these tables directly; every change goes through an RPC.
-- Migrations are append-only: never edit this file after it has been applied.

-- ---------------------------------------------------------------------------
-- messages
-- ---------------------------------------------------------------------------
create table public.messages (
  id          uuid primary key default gen_random_uuid(),
  request_id  uuid not null references public.service_requests (id) on delete cascade,
  sender_id   uuid not null references public.profiles (id) on delete cascade,
  body        text not null,
  kind        text not null default 'text',
  sent_at     timestamptz not null default now(),
  read_at     timestamptz,
  constraint message_body_length check (char_length(btrim(body)) between 1 and 1000),
  constraint message_kind_known  check (kind in ('text'))
);

create index messages_request_idx on public.messages (request_id, sent_at);

alter table public.messages enable row level security;

create policy messages_select_parties
  on public.messages for select to authenticated
  using (
    exists (
      select 1 from public.service_requests r
       where r.id = messages.request_id
         and (r.client_id = (select auth.uid())
              or r.mechanic_id = (select auth.uid())
              or public.is_admin())
    )
  );

revoke all on public.messages from anon, authenticated;
grant select on public.messages to authenticated;

-- Messages stream to the apps. Realtime still applies the policy above.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.messages;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- send_message: the client or the assigned mechanic, while the job is active
-- (accepted, en_route, arrived or in_service). Returns the message id.
-- ---------------------------------------------------------------------------
create or replace function public.send_message(p_request_id uuid, p_body text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid  uuid := (select auth.uid());
  r    public.service_requests;
  text_ text := btrim(coalesce(p_body, ''));
  mid  uuid;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id;
  if not found or (uid <> r.client_id and uid is distinct from r.mechanic_id) then
    raise exception 'You are not part of this job.' using errcode = '42501';
  end if;
  if r.status not in ('accepted', 'en_route', 'arrived', 'in_service') then
    raise exception 'Chat is closed for this job.' using errcode = '55000';
  end if;
  if char_length(text_) not between 1 and 1000 then
    raise exception 'A message is 1 to 1000 characters.' using errcode = '22023';
  end if;

  insert into public.messages (request_id, sender_id, body)
  values (r.id, uid, text_)
  returning id into mid;
  return mid;
end;
$$;

revoke execute on function public.send_message(uuid, text) from public, anon;
grant  execute on function public.send_message(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- mark_messages_read: the read tick. Marks the other party's unread messages.
-- Works on a finished job too (reading the history). Returns how many.
-- ---------------------------------------------------------------------------
create or replace function public.mark_messages_read(p_request_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  r   public.service_requests;
  n   int;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id;
  if not found or (uid <> r.client_id and uid is distinct from r.mechanic_id) then
    raise exception 'You are not part of this job.' using errcode = '42501';
  end if;

  update public.messages
     set read_at = now()
   where request_id = r.id and sender_id <> uid and read_at is null;
  get diagnostics n = row_count;
  return n;
end;
$$;

revoke execute on function public.mark_messages_read(uuid) from public, anon;
grant  execute on function public.mark_messages_read(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- The start code gets a try counter. A wrong code is an answer, not an error:
-- the function returns ok = false so the counter is saved (an exception would
-- roll it back). Five wrong codes in a row lock the job for 60 seconds.
-- ---------------------------------------------------------------------------
alter table public.request_start_codes
  add column attempts     int not null default 0,
  add column locked_until timestamptz;

-- ---------------------------------------------------------------------------
-- verify_start_otp: arrived -> in_service, only with the client's code.
-- Returns {ok: true} or {ok: false, attempts_left, locked_seconds?}.
-- ---------------------------------------------------------------------------
create or replace function public.verify_start_otp(p_request_id uuid, p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid  uuid := (select auth.uid());
  r    public.service_requests;
  sc   public.request_start_codes;
  tries int;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if not found or r.mechanic_id is distinct from uid then
    raise exception 'Only the assigned mechanic can start this job.' using errcode = '42501';
  end if;
  if r.status = 'in_service' then
    raise exception 'This job has already started.' using errcode = '55000';
  end if;
  if r.status <> 'arrived' then
    raise exception 'Mark yourself as arrived before you enter the start code.' using errcode = '55000';
  end if;
  if p_code is null or p_code !~ '^[0-9]{4}$' then
    raise exception 'The start code is four digits.' using errcode = '22023';
  end if;

  select * into sc from public.request_start_codes where request_id = r.id for update;
  if not found then
    raise exception 'This job has no start code.' using errcode = '55000';
  end if;
  if sc.locked_until is not null and sc.locked_until > now() then
    raise exception 'Too many wrong codes. Try again in % seconds.',
      ceil(extract(epoch from (sc.locked_until - now())))::int using errcode = '55000';
  end if;

  if sc.code = p_code then
    update public.service_requests
       set status = 'in_service', started_at = now()
     where id = r.id;
    update public.request_start_codes
       set attempts = 0, locked_until = null
     where request_id = r.id;
    return jsonb_build_object('ok', true);
  end if;

  tries := sc.attempts + 1;
  if tries >= 5 then
    update public.request_start_codes
       set attempts = 0, locked_until = now() + interval '60 seconds'
     where request_id = r.id;
    return jsonb_build_object('ok', false, 'attempts_left', 0, 'locked_seconds', 60);
  end if;

  update public.request_start_codes set attempts = tries where request_id = r.id;
  return jsonb_build_object('ok', false, 'attempts_left', 5 - tries);
end;
$$;

revoke execute on function public.verify_start_otp(uuid, text) from public, anon;
grant  execute on function public.verify_start_otp(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- save_mechanic_position: the last known point of an approved mechanic.
-- ---------------------------------------------------------------------------
create or replace function public.save_mechanic_position(p_lat double precision, p_lng double precision)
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
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'that position is not on the map' using errcode = '22023';
  end if;

  update public.mechanic_profiles
     set lat = p_lat, lng = p_lng, last_seen = now()
   where user_id = uid and verification = 'approved';
  if not found then
    raise exception 'Only an approved mechanic can share a position.' using errcode = '42501';
  end if;
end;
$$;

revoke execute on function public.save_mechanic_position(double precision, double precision) from public, anon;
grant  execute on function public.save_mechanic_position(double precision, double precision) to authenticated;
