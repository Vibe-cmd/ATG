-- 0008_billing.sql  (Phase 4)
-- The money side of a job: quotes, payments, reviews, the history list and the
-- mechanic's earnings for today.
--
--   quotes    built by the assigned mechanic once the job has started, totalled
--             by the server, answered by the client. A rejection allows a new
--             quote; an accepted price is final.
--   payments  one per job (a unique index), the amount always taken from the
--             accepted quote. Payment itself is simulated in the app behind
--             PaymentService (DESIGN.md section 6); only its receipt number
--             reaches the database.
--   reviews   one per job, from the client; submit_review moves the mechanic's
--             rating_avg and jobs_count.
--
-- set_request_status is replaced here: a job cannot be completed while a
-- quote is unanswered or rejected (no quote at all is allowed: nothing to bill).
--
-- Nobody writes these tables directly; every change goes through an RPC.
-- Migrations are append-only: never edit this file after it has been applied.

-- ---------------------------------------------------------------------------
-- quotes
-- ---------------------------------------------------------------------------
create table public.quotes (
  id            uuid primary key default gen_random_uuid(),
  request_id    uuid not null references public.service_requests (id) on delete cascade,
  mechanic_id   uuid not null references public.mechanic_profiles (user_id) on delete cascade,
  items         jsonb         not null,
  total         numeric(10, 2) not null,
  status        public.quote_status_t not null default 'proposed',
  created_at    timestamptz   not null default now(),
  responded_at  timestamptz,
  constraint quote_total_range check (total > 0 and total <= 200000)
);

-- At most one quote is alive per job: waiting for an answer, or accepted.
create unique index quotes_one_live_per_request
  on public.quotes (request_id)
  where status in ('proposed', 'accepted');

create index quotes_request_idx on public.quotes (request_id, created_at desc);

-- ---------------------------------------------------------------------------
-- payments
-- ---------------------------------------------------------------------------
create table public.payments (
  id          uuid primary key default gen_random_uuid(),
  request_id  uuid not null references public.service_requests (id) on delete cascade,
  payer_id    uuid not null references public.profiles (id) on delete cascade,
  method      public.pay_method_t not null,
  amount      numeric(10, 2) not null,
  status      text        not null default 'paid',
  receipt_no  text        not null,
  paid_at     timestamptz not null default now(),
  constraint payments_one_per_request unique (request_id),
  constraint payments_receipt_unique  unique (receipt_no),
  constraint payments_amount_positive check (amount > 0),
  constraint payments_status_known    check (status in ('paid')),
  constraint payments_receipt_format  check (receipt_no ~ '^ATG-[0-9]{6}-[0-9]{4}$')
);

create index payments_paid_at_idx on public.payments (paid_at desc);

-- ---------------------------------------------------------------------------
-- reviews
-- ---------------------------------------------------------------------------
create table public.reviews (
  id           uuid primary key default gen_random_uuid(),
  request_id   uuid not null unique references public.service_requests (id) on delete cascade,
  reviewer_id  uuid not null references public.profiles (id) on delete cascade,
  mechanic_id  uuid not null references public.mechanic_profiles (user_id) on delete cascade,
  rating       int  not null,
  comment      text,
  created_at   timestamptz not null default now(),
  constraint review_rating_range   check (rating between 1 and 5),
  constraint review_comment_length check (comment is null or char_length(comment) <= 500)
);

create index reviews_mechanic_idx on public.reviews (mechanic_id, created_at desc);

-- ---------------------------------------------------------------------------
-- Row level security: the two parties of the job and admins read; nobody writes.
-- ---------------------------------------------------------------------------
alter table public.quotes   enable row level security;
alter table public.payments enable row level security;
alter table public.reviews  enable row level security;

create policy quotes_select_parties
  on public.quotes for select to authenticated
  using (
    exists (
      select 1 from public.service_requests r
       where r.id = quotes.request_id
         and (r.client_id = (select auth.uid())
              or r.mechanic_id = (select auth.uid())
              or public.is_admin())
    )
  );

create policy payments_select_parties
  on public.payments for select to authenticated
  using (
    exists (
      select 1 from public.service_requests r
       where r.id = payments.request_id
         and (r.client_id = (select auth.uid())
              or r.mechanic_id = (select auth.uid())
              or public.is_admin())
    )
  );

create policy reviews_select_parties
  on public.reviews for select to authenticated
  using (
    exists (
      select 1 from public.service_requests r
       where r.id = reviews.request_id
         and (r.client_id = (select auth.uid())
              or r.mechanic_id = (select auth.uid())
              or public.is_admin())
    )
  );

revoke all on public.quotes, public.payments, public.reviews from anon, authenticated;
grant select on public.quotes, public.payments, public.reviews to authenticated;

-- Quotes and payments stream to the apps (the client sees a quote arrive, the
-- mechanic sees the payment land). Realtime still applies the policies above.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.quotes;
    alter publication supabase_realtime add table public.payments;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- propose_quote: the assigned mechanic, once the job has started.
-- items is [{"label": text, "qty": 1..99, "price": > 0}] with 1 to 10 lines;
-- the server computes the total. An unanswered quote is revised in place; after
-- a rejection a new quote is a new row; an accepted quote cannot change.
-- ---------------------------------------------------------------------------
create or replace function public.propose_quote(p_request_id uuid, p_items jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid    uuid := (select auth.uid());
  r      public.service_requests;
  q      public.quotes;
  e      jsonb;
  clean  jsonb := '[]'::jsonb;
  total_ numeric := 0;
  qty_   int;
  price_ numeric;
  label_ text;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if not found or r.mechanic_id is distinct from uid then
    raise exception 'Only the assigned mechanic can quote this job.' using errcode = '42501';
  end if;
  if r.status <> 'in_service' then
    raise exception 'Start the job (enter the client''s code) before you send a quote.' using errcode = '55000';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) not between 1 and 10 then
    raise exception 'A quote has 1 to 10 lines.' using errcode = '22023';
  end if;

  for e in select * from jsonb_array_elements(p_items) loop
    if jsonb_typeof(e) <> 'object'
       or jsonb_typeof(e -> 'label') is distinct from 'string'
       or jsonb_typeof(e -> 'qty') is distinct from 'number'
       or jsonb_typeof(e -> 'price') is distinct from 'number' then
      raise exception 'Each line needs a label, a quantity and a price.' using errcode = '22023';
    end if;
    label_ := btrim(e ->> 'label');
    if char_length(label_) not between 1 and 60 then
      raise exception 'A line label is 1 to 60 characters.' using errcode = '22023';
    end if;
    if (e ->> 'qty') !~ '^[0-9]{1,2}$' then
      raise exception 'A quantity is a whole number from 1 to 99.' using errcode = '22023';
    end if;
    qty_ := (e ->> 'qty')::int;
    if qty_ not between 1 and 99 then
      raise exception 'A quantity is a whole number from 1 to 99.' using errcode = '22023';
    end if;
    price_ := round((e ->> 'price')::numeric, 2);
    if price_ <= 0 or price_ > 100000 then
      raise exception 'A price is more than 0 and at most 100000.' using errcode = '22023';
    end if;
    total_ := total_ + qty_ * price_;
    clean := clean || jsonb_build_array(jsonb_build_object('label', label_, 'qty', qty_, 'price', price_));
  end loop;

  if total_ <= 0 or total_ > 200000 then
    raise exception 'The quote total must be more than 0 and at most 200000.' using errcode = '22023';
  end if;

  select * into q from public.quotes
   where request_id = r.id and status in ('proposed', 'accepted');
  if found and q.status = 'accepted' then
    raise exception 'The client has already accepted a quote for this job.' using errcode = '55000';
  end if;

  if found then
    update public.quotes
       set items = clean, total = total_, created_at = now()
     where id = q.id;
    return q.id;
  end if;

  insert into public.quotes (request_id, mechanic_id, items, total)
  values (r.id, uid, clean, total_)
  returning id into q.id;
  return q.id;
end;
$$;

revoke execute on function public.propose_quote(uuid, jsonb) from public, anon;
grant  execute on function public.propose_quote(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- respond_quote: the client accepts or rejects a proposed quote, once.
-- ---------------------------------------------------------------------------
create or replace function public.respond_quote(p_quote_id uuid, p_accept boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  q   public.quotes;
  r   public.service_requests;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if p_accept is null then
    raise exception 'Accept or reject the quote.' using errcode = '22023';
  end if;

  select * into q from public.quotes where id = p_quote_id;
  if not found then
    raise exception 'That quote does not exist.' using errcode = '42501';
  end if;

  select * into r from public.service_requests where id = q.request_id for update;
  if r.client_id <> uid then
    raise exception 'Only the client answers a quote.' using errcode = '42501';
  end if;

  -- Read again under the lock: the mechanic may have revised it meanwhile.
  select * into q from public.quotes where id = p_quote_id for update;
  if q.status <> 'proposed' then
    raise exception 'This quote has already been answered.' using errcode = '55000';
  end if;
  if r.status <> 'in_service' then
    raise exception 'This job is no longer open for a quote.' using errcode = '55000';
  end if;

  update public.quotes
     set status = case when p_accept then 'accepted'::public.quote_status_t
                       else 'rejected'::public.quote_status_t end,
         responded_at = now()
   where id = q.id;
end;
$$;

revoke execute on function public.respond_quote(uuid, boolean) from public, anon;
grant  execute on function public.respond_quote(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- set_request_status: replaces the Phase 3 version. The only change is the
-- completed step, which now checks the quote.
--   accepted -> en_route -> arrived, and in_service -> completed.
-- in_service is entered only by verify_start_otp.
-- ---------------------------------------------------------------------------
create or replace function public.set_request_status(
  p_request_id uuid,
  p_status     public.request_status_t
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  r   public.service_requests;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if not found or r.mechanic_id is distinct from uid then
    raise exception 'Only the assigned mechanic can change this job.' using errcode = '42501';
  end if;

  if r.status = 'accepted' and p_status = 'en_route' then
    update public.service_requests set status = 'en_route' where id = r.id;
  elsif r.status = 'en_route' and p_status = 'arrived' then
    update public.service_requests set status = 'arrived', arrived_at = now() where id = r.id;
  elsif r.status = 'arrived' and p_status = 'in_service' then
    raise exception 'The job starts when the client''s start code is entered.' using errcode = '55000';
  elsif r.status = 'in_service' and p_status = 'completed' then
    if exists (select 1 from public.quotes q where q.request_id = r.id)
       and not exists (select 1 from public.quotes q where q.request_id = r.id and q.status = 'accepted') then
      raise exception 'The client has not accepted the quote yet.' using errcode = '55000';
    end if;
    update public.service_requests set status = 'completed', completed_at = now() where id = r.id;
  else
    raise exception 'That is not a valid next step for this job.' using errcode = '55000';
  end if;
end;
$$;

revoke execute on function public.set_request_status(uuid, public.request_status_t) from public, anon;
grant  execute on function public.set_request_status(uuid, public.request_status_t) to authenticated;

-- ---------------------------------------------------------------------------
-- pay_request: the client pays a completed job once. The amount is the
-- accepted quote's total whatever the app says. p_receipt_no is the number the
-- payment service returned (ATG-YYMMDD-NNNN); it must be unique.
-- ---------------------------------------------------------------------------
create or replace function public.pay_request(
  p_request_id uuid,
  p_method     public.pay_method_t,
  p_receipt_no text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid   uuid := (select auth.uid());
  r     public.service_requests;
  q     public.quotes;
  pid   uuid;
  cname text;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if not found or r.client_id <> uid then
    raise exception 'Only the client pays for a job.' using errcode = '42501';
  end if;
  if p_method is null or p_receipt_no is null or p_receipt_no !~ '^ATG-[0-9]{6}-[0-9]{4}$' then
    raise exception 'The payment needs a method and a receipt number.' using errcode = '22023';
  end if;
  if r.status <> 'completed' then
    raise exception 'You can pay once the mechanic has finished the job.' using errcode = '55000';
  end if;

  select * into q from public.quotes where request_id = r.id and status = 'accepted';
  if not found then
    raise exception 'There is nothing to pay for this job.' using errcode = '55000';
  end if;

  begin
    insert into public.payments (request_id, payer_id, method, amount, receipt_no)
    values (r.id, uid, p_method, q.total, p_receipt_no)
    returning id into pid;
  exception when unique_violation then
    get stacked diagnostics cname = constraint_name;
    if cname = 'payments_receipt_unique' then
      raise exception 'That receipt number is already used. Please try again.' using errcode = '55000';
    end if;
    raise exception 'This job is already paid.' using errcode = '55000';
  end;
  return pid;
end;
$$;

revoke execute on function public.pay_request(uuid, public.pay_method_t, text) from public, anon;
grant  execute on function public.pay_request(uuid, public.pay_method_t, text) to authenticated;

-- ---------------------------------------------------------------------------
-- submit_review: the client rates a completed job once. The mechanic's
-- rating_avg becomes the running average (kept to one decimal) and jobs_count
-- goes up by one.
-- ---------------------------------------------------------------------------
create or replace function public.submit_review(
  p_request_id uuid,
  p_rating     int,
  p_comment    text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid      uuid := (select auth.uid());
  r        public.service_requests;
  comment_ text := left(nullif(btrim(coalesce(p_comment, '')), ''), 501);
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into r from public.service_requests where id = p_request_id for update;
  if not found or r.client_id <> uid then
    raise exception 'Only the client reviews a job.' using errcode = '42501';
  end if;
  if p_rating is null or p_rating not between 1 and 5 then
    raise exception 'A rating is 1 to 5 stars.' using errcode = '22023';
  end if;
  if comment_ is not null and char_length(comment_) > 500 then
    raise exception 'A comment is at most 500 characters.' using errcode = '22023';
  end if;
  if r.status <> 'completed' or r.mechanic_id is null then
    raise exception 'You can review a job once it is completed.' using errcode = '55000';
  end if;

  begin
    insert into public.reviews (request_id, reviewer_id, mechanic_id, rating, comment)
    values (r.id, uid, r.mechanic_id, p_rating, comment_);
  exception when unique_violation then
    raise exception 'You have already reviewed this job.' using errcode = '55000';
  end;

  update public.mechanic_profiles
     set rating_avg = round((rating_avg * jobs_count + p_rating) / (jobs_count + 1), 1),
         jobs_count = jobs_count + 1
   where user_id = r.mechanic_id;
end;
$$;

revoke execute on function public.submit_review(uuid, int, text) from public, anon;
grant  execute on function public.submit_review(uuid, int, text) to authenticated;

-- ---------------------------------------------------------------------------
-- job_history: the caller's finished jobs, newest first, for one side.
--   p_as = 'client'   the jobs they asked for; "other" is the mechanic
--   p_as = 'mechanic' the jobs they did; "other" is the client
-- Active jobs are not history. At most 100 rows.
-- ---------------------------------------------------------------------------
create or replace function public.job_history(p_as text)
returns table (
  request_id     uuid,
  kind           public.request_kind_t,
  problem        public.problem_t,
  status         public.request_status_t,
  created_at     timestamptz,
  completed_at   timestamptz,
  address_text   text,
  vehicle_label  text,
  reg_number     text,
  other_id       uuid,
  other_name     text,
  other_workshop text,
  est_min        int,
  est_max        int,
  total          numeric,
  paid           boolean,
  paid_method    public.pay_method_t,
  receipt_no     text,
  paid_at        timestamptz,
  rating         int,
  comment        text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if p_as is null or p_as not in ('client', 'mechanic') then
    raise exception 'History is for the client or the mechanic side.' using errcode = '22023';
  end if;

  return query
  select r.id, r.kind, r.problem, r.status, r.created_at, r.completed_at, r.address_text,
         nullif(btrim(coalesce(v.make, '') || ' ' || coalesce(v.model, '')), ''),
         v.reg_number,
         case when p_as = 'client' then r.mechanic_id else r.client_id end,
         op.full_name,
         case when p_as = 'client' then m.workshop_name else null end,
         r.est_min, r.est_max,
         q.total,
         (pay.id is not null),
         pay.method, pay.receipt_no, pay.paid_at,
         rv.rating, rv.comment
    from public.service_requests r
    left join public.vehicles v  on v.id = r.vehicle_id
    left join public.profiles op on op.id = case when p_as = 'client' then r.mechanic_id else r.client_id end
    left join public.mechanic_profiles m on m.user_id = r.mechanic_id
    left join public.quotes q    on q.request_id = r.id and q.status = 'accepted'
    left join public.payments pay on pay.request_id = r.id
    left join public.reviews rv  on rv.request_id = r.id
   where case when p_as = 'client' then r.client_id = uid else r.mechanic_id = uid end
     and r.status in ('completed', 'cancelled', 'expired')
   order by coalesce(r.completed_at, r.created_at) desc
   limit 100;
end;
$$;

revoke execute on function public.job_history(text) from public, anon;
grant  execute on function public.job_history(text) to authenticated;

-- ---------------------------------------------------------------------------
-- mechanic_earnings_today: what customers paid this mechanic today (India time).
-- ---------------------------------------------------------------------------
create or replace function public.mechanic_earnings_today()
returns numeric
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  e   numeric;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select coalesce(sum(p.amount), 0) into e
    from public.payments p
    join public.service_requests r on r.id = p.request_id
   where r.mechanic_id = uid
     and p.paid_at >= (date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata');
  return e;
end;
$$;

revoke execute on function public.mechanic_earnings_today() from public, anon;
grant  execute on function public.mechanic_earnings_today() to authenticated;
