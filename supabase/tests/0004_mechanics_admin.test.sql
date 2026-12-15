-- 0004_mechanics_admin.test.sql  (Phase 2)
-- Proves mechanic verification: a mechanic cannot change their own
-- `verification`, others cannot read `mechanic-docs`, only admins review, only
-- an approved mechanic goes online, and every admin action is logged.
--
-- How to run: paste the whole file into the Supabase SQL editor and run it.
-- It runs as the postgres role, creates throw-away users, switches role to
-- "authenticated" / "anon" the way the API does, and ends with ROLLBACK, so
-- nothing is saved. Each check raises "FAIL: ..." on a problem; when every
-- check passes you see the NOTICE lines "PASS: ..." and "ALL PASSED".
--
-- Needs migrations 0001 to 0004 applied.
--   A = mechanic applicant, B = another client, C = admin.

begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'mech-a@example.invalid', '{"full_name":"Mech A"}'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'mech-b@example.invalid', '{"full_name":"Client B"}'),
  ('cccccccc-0000-0000-0000-000000000003', 'mech-c@example.invalid', '{"full_name":"Admin C"}');

-- C becomes admin the way supabase/README.md tells a human to (as postgres).
update public.profiles
   set roles = array['client', 'admin']::public.role_t[]
 where id = 'cccccccc-0000-0000-0000-000000000003';

-- 1. A applies; the row is pending and A gains the mechanic role ----------------
do $$
declare v public.verification_t; r public.role_t[]; n int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  perform public.submit_mechanic_application(
    'Shivaji Nagar Garage', 'FC Road', 'Shivajinagar', 9,
    array['flat_tyre', 'dead_battery'], array['car', 'bike']::public.vehicle_kind_t[], 6, true);

  select verification into v from public.mechanic_profiles where user_id = 'aaaaaaaa-0000-0000-0000-000000000001';
  select roles into r from public.profiles where id = 'aaaaaaaa-0000-0000-0000-000000000001';
  if v is distinct from 'pending' then raise exception 'FAIL: a new application must be pending, got %', v; end if;
  if not ('mechanic' = any (r)) then raise exception 'FAIL: applicant did not get the mechanic role'; end if;

  -- Bad input is refused.
  begin
    perform public.submit_mechanic_application('X', null, null, 1, array['flat_tyre'],
      array['car']::public.vehicle_kind_t[], 5, false);
    raise exception 'FAIL: a one-letter workshop name was accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.submit_mechanic_application('Good Name', null, null, 1, array['made_up'],
      array['car']::public.vehicle_kind_t[], 5, false);
    raise exception 'FAIL: an unknown speciality was accepted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.submit_mechanic_application('Good Name', null, null, 1, array['flat_tyre'],
      array['car']::public.vehicle_kind_t[], 99, false);
    raise exception 'FAIL: a 99 km radius was accepted';
  exception when invalid_parameter_value then null; end;

  -- The role switch now allows mechanic mode.
  perform public.set_active_role('mechanic');
  select count(*) into n from public.mechanic_profiles;
  reset role;
  if n <> 1 then raise exception 'FAIL: A should see exactly their own mechanic row, saw %', n; end if;
  raise notice 'PASS: applying creates a pending mechanic and adds the mechanic role';
end $$;

-- 2. A cannot change their own verification (or write the tables at all) -------
do $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    update public.mechanic_profiles set verification = 'approved'
     where user_id = 'aaaaaaaa-0000-0000-0000-000000000001';
    raise exception 'FAIL: a mechanic changed their own verification';
  exception when insufficient_privilege then null; end;

  begin
    update public.mechanic_profiles set is_online = true
     where user_id = 'aaaaaaaa-0000-0000-0000-000000000001';
    raise exception 'FAIL: a mechanic set is_online directly';
  exception when insufficient_privilege then null; end;

  begin
    update public.mechanic_profiles set rating_avg = 5, jobs_count = 999
     where user_id = 'aaaaaaaa-0000-0000-0000-000000000001';
    raise exception 'FAIL: a mechanic edited their own rating';
  exception when insufficient_privilege then null; end;

  begin
    insert into public.mechanic_documents (mechanic_id, doc_type, file_path, review_status)
    values ('aaaaaaaa-0000-0000-0000-000000000001', 'govt_id', 'x/y.png', 'approved');
    raise exception 'FAIL: a mechanic inserted an approved document directly';
  exception when insufficient_privilege then null; end;

  begin
    delete from public.admin_actions;
    raise exception 'FAIL: a mechanic wrote to admin_actions';
  exception when insufficient_privilege then null; end;

  reset role;
  raise notice 'PASS: a mechanic cannot change their own verification, rating or documents';
end $$;

-- 3. Documents: own folder only; the three required ones recorded ---------------
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  perform public.submit_mechanic_document('govt_id',    'aaaaaaaa-0000-0000-0000-000000000001/govt_id.png');
  perform public.submit_mechanic_document('trade_cert', 'aaaaaaaa-0000-0000-0000-000000000001/trade_cert.png');
  perform public.submit_mechanic_document('selfie',     'aaaaaaaa-0000-0000-0000-000000000001/selfie.png');

  begin
    perform public.submit_mechanic_document('govt_id', 'bbbbbbbb-0000-0000-0000-000000000002/stolen.png');
    raise exception 'FAIL: a document pointed at another user''s folder';
  exception when insufficient_privilege then null; end;

  select count(*) into n from public.mechanic_documents;
  reset role;
  if n <> 3 then raise exception 'FAIL: expected 3 documents, saw %', n; end if;
  raise notice 'PASS: documents are recorded only for the caller''s own folder';
end $$;

-- 4. Other users cannot read A's rows; the admin can ----------------------------
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'bbbbbbbb-0000-0000-0000-000000000002', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.mechanic_profiles;
  if n <> 0 then raise exception 'FAIL: client B sees % mechanic rows', n; end if;
  select count(*) into n from public.mechanic_documents;
  if n <> 0 then raise exception 'FAIL: client B sees % mechanic documents', n; end if;
  select count(*) into n from public.admin_actions;
  if n <> 0 then raise exception 'FAIL: client B reads the audit log'; end if;
  reset role;

  perform set_config('request.jwt.claims',
    json_build_object('sub', 'cccccccc-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.mechanic_profiles;
  if n <> 1 then raise exception 'FAIL: the admin should see 1 mechanic row, saw %', n; end if;
  select count(*) into n from public.mechanic_documents;
  if n <> 3 then raise exception 'FAIL: the admin should see 3 documents, saw %', n; end if;
  reset role;
  raise notice 'PASS: only the owner and the admin read mechanic rows and documents';
end $$;

-- 5. Non-admins cannot use the admin RPCs --------------------------------------
do $$
declare doc uuid;
begin
  select id into doc from public.mechanic_documents where doc_type = 'govt_id';

  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    perform public.admin_review_document(doc, 'approved');
    raise exception 'FAIL: a mechanic approved their own document';
  exception when insufficient_privilege then null; end;

  begin
    perform public.admin_set_verification('aaaaaaaa-0000-0000-0000-000000000001', 'approved');
    raise exception 'FAIL: a mechanic approved themselves';
  exception when insufficient_privilege then null; end;

  reset role;
  raise notice 'PASS: admin RPCs refuse non-admins';
end $$;

-- 6. Approval needs every required document approved; reasons are required ------
do $$
declare doc record; v public.verification_t;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'cccccccc-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set local role authenticated;

  begin
    perform public.admin_set_verification('aaaaaaaa-0000-0000-0000-000000000001', 'approved');
    raise exception 'FAIL: approved with no documents reviewed';
  exception when object_not_in_prerequisite_state then null; end;

  begin
    perform public.admin_set_verification('aaaaaaaa-0000-0000-0000-000000000001', 'rejected');
    raise exception 'FAIL: rejected without a reason';
  exception when invalid_parameter_value then null; end;

  begin
    perform public.admin_review_document(
      (select id from public.mechanic_documents where doc_type = 'govt_id'), 'rejected');
    raise exception 'FAIL: rejected a document without a note';
  exception when invalid_parameter_value then null; end;

  -- Approve two of the three: still not enough.
  for doc in select id from public.mechanic_documents where doc_type in ('govt_id', 'trade_cert') loop
    perform public.admin_review_document(doc.id, 'approved');
  end loop;
  begin
    perform public.admin_set_verification('aaaaaaaa-0000-0000-0000-000000000001', 'approved');
    raise exception 'FAIL: approved with the selfie not yet approved';
  exception when object_not_in_prerequisite_state then null; end;

  perform public.admin_review_document(
    (select id from public.mechanic_documents where doc_type = 'selfie'), 'approved');
  perform public.admin_set_verification('aaaaaaaa-0000-0000-0000-000000000001', 'approved');

  select verification into v from public.mechanic_profiles where user_id = 'aaaaaaaa-0000-0000-0000-000000000001';
  reset role;
  if v <> 'approved' then raise exception 'FAIL: expected approved, got %', v; end if;
  raise notice 'PASS: approval needs all three documents approved and reasons are required';
end $$;

-- 7. Only an approved mechanic goes online; suspending forces offline -----------
do $$
declare online boolean;
begin
  -- Pending mechanics cannot go online. Use a second mechanic for that.
  insert into auth.users (id, email, raw_user_meta_data)
  values ('dddddddd-0000-0000-0000-000000000004', 'mech-d@example.invalid', '{"full_name":"Mech D"}');

  perform set_config('request.jwt.claims',
    json_build_object('sub', 'dddddddd-0000-0000-0000-000000000004', 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.submit_mechanic_application('D Garage', null, null, 2, array['towing'],
    array['car']::public.vehicle_kind_t[], 5, false);
  begin
    perform public.set_mechanic_online(true, 18.55, 73.78);
    raise exception 'FAIL: a pending mechanic went online';
  exception when insufficient_privilege then null; end;
  reset role;

  -- The database also refuses it outright (check constraint).
  begin
    update public.mechanic_profiles set is_online = true where user_id = 'dddddddd-0000-0000-0000-000000000004';
    raise exception 'FAIL: the table allowed a pending mechanic to be online';
  exception when check_violation then null; end;

  -- Approved A goes online, then is suspended and is taken offline.
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_mechanic_online(true, 18.559, 73.7868);
  select is_online into online from public.mechanic_profiles where user_id = 'aaaaaaaa-0000-0000-0000-000000000001';
  if not online then raise exception 'FAIL: an approved mechanic could not go online'; end if;
  reset role;

  perform set_config('request.jwt.claims',
    json_build_object('sub', 'cccccccc-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.admin_set_verification('aaaaaaaa-0000-0000-0000-000000000001', 'suspended', 'Complaint under review');
  select is_online into online from public.mechanic_profiles where user_id = 'aaaaaaaa-0000-0000-0000-000000000001';
  reset role;
  if online then raise exception 'FAIL: a suspended mechanic stayed online'; end if;
  raise notice 'PASS: only approved mechanics go online and suspending takes them offline';
end $$;

-- 8. Rejected mechanics can resubmit; suspended and approved cannot -------------
do $$
declare v public.verification_t; why text; n int;
begin
  -- Reject D (pending) with a reason.
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'cccccccc-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.admin_set_verification('dddddddd-0000-0000-0000-000000000004', 'rejected', 'Photo is blurry');
  reset role;

  -- D sees the reason, then resubmits: back to pending, reason cleared.
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'dddddddd-0000-0000-0000-000000000004', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select verification, reject_reason into v, why from public.mechanic_profiles
   where user_id = 'dddddddd-0000-0000-0000-000000000004';
  if v <> 'rejected' or why <> 'Photo is blurry' then
    raise exception 'FAIL: D should see the rejection and its reason';
  end if;
  perform public.submit_mechanic_application('D Garage Pune', null, null, 3, array['towing', 'lockout'],
    array['car']::public.vehicle_kind_t[], 8, false);
  select verification, reject_reason into v, why from public.mechanic_profiles
   where user_id = 'dddddddd-0000-0000-0000-000000000004';
  reset role;
  if v <> 'pending' or why is not null then
    raise exception 'FAIL: resubmitting must return to pending and clear the reason';
  end if;

  -- A is suspended: cannot reset their own review by resubmitting.
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin
    perform public.submit_mechanic_application('A Again', null, null, 9, array['flat_tyre'],
      array['car']::public.vehicle_kind_t[], 5, false);
    raise exception 'FAIL: a suspended mechanic resubmitted';
  exception when insufficient_privilege then null; end;
  begin
    perform public.submit_mechanic_document('selfie', 'aaaaaaaa-0000-0000-0000-000000000001/selfie2.png');
    raise exception 'FAIL: a suspended mechanic replaced a document';
  exception when insufficient_privilege then null; end;
  reset role;

  -- The admin can reinstate A (documents are still approved).
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'cccccccc-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.admin_set_verification('aaaaaaaa-0000-0000-0000-000000000001', 'approved');
  select count(*) into n from public.mechanic_profiles
   where user_id = 'aaaaaaaa-0000-0000-0000-000000000001' and verification = 'approved' and reject_reason is null;
  reset role;
  if n <> 1 then raise exception 'FAIL: reinstating did not approve and clear the reason'; end if;
  raise notice 'PASS: rejected mechanics resubmit; suspended ones cannot; admin can reinstate';
end $$;

-- 9. Every admin action is in admin_actions ------------------------------------
do $$
declare n int; kinds text[];
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'cccccccc-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set local role authenticated;

  select count(*), array_agg(distinct action order by action) into n, kinds from public.admin_actions;
  reset role;

  -- 3 document approvals + 1 approve + 1 suspend + 1 reject (D) + 1 reinstate = 7
  if n <> 7 then raise exception 'FAIL: expected 7 audit rows, saw %', n; end if;
  if kinds <> array['document_approved', 'verification_approved', 'verification_rejected', 'verification_suspended'] then
    raise exception 'FAIL: unexpected audit actions %', kinds;
  end if;
  if exists (select 1 from public.admin_actions where admin_id <> 'cccccccc-0000-0000-0000-000000000003') then
    raise exception 'FAIL: an audit row names the wrong admin';
  end if;
  raise notice 'PASS: every admin action is recorded in admin_actions';
end $$;

-- 10. Storage: documents are private to the owner and the admin ------------------
do $$
declare n int;
begin
  -- A uploads into their own folder.
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
  set local role authenticated;
  insert into storage.objects (bucket_id, name)
  values ('mechanic-docs', 'aaaaaaaa-0000-0000-0000-000000000001/selfie.png');

  -- ... but not into B's folder.
  begin
    insert into storage.objects (bucket_id, name)
    values ('mechanic-docs', 'bbbbbbbb-0000-0000-0000-000000000002/planted.png');
    raise exception 'FAIL: A uploaded into B''s folder';
  exception when insufficient_privilege then null; end;
  reset role;

  -- B cannot read A's document.
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'bbbbbbbb-0000-0000-0000-000000000002', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from storage.objects where bucket_id = 'mechanic-docs';
  if n <> 0 then raise exception 'FAIL: client B can list % mechanic documents', n; end if;
  reset role;

  -- Signed-out callers cannot read it either.
  set local role anon;
  select count(*) into n from storage.objects where bucket_id = 'mechanic-docs';
  if n <> 0 then raise exception 'FAIL: anon can list mechanic documents'; end if;
  reset role;

  -- The admin can read it.
  perform set_config('request.jwt.claims',
    json_build_object('sub', 'cccccccc-0000-0000-0000-000000000003', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from storage.objects where bucket_id = 'mechanic-docs';
  reset role;
  if n <> 1 then raise exception 'FAIL: the admin should see 1 document, saw %', n; end if;

  -- The bucket itself is private and size-limited.
  if exists (select 1 from storage.buckets where id = 'mechanic-docs' and public) then
    raise exception 'FAIL: mechanic-docs must be a private bucket';
  end if;
  if not exists (select 1 from storage.buckets where id = 'avatars' and public) then
    raise exception 'FAIL: avatars should be a public bucket';
  end if;
  raise notice 'PASS: mechanic-docs is private to the owner and the admin';
end $$;

-- 11. Signed-out callers get nothing -------------------------------------------
do $$
begin
  set local role anon;
  begin
    perform count(*) from public.mechanic_profiles;
    raise exception 'FAIL: anon can query mechanic_profiles';
  exception when insufficient_privilege then null; end;
  begin
    perform public.set_mechanic_online(false);
    raise exception 'FAIL: anon can call set_mechanic_online';
  exception when insufficient_privilege then null; end;
  reset role;
  raise notice 'PASS: signed-out callers cannot read mechanics or call their RPCs';
end $$;

do $$ begin raise notice 'ALL PASSED (nothing was saved: the script rolls back)'; end $$;

rollback;
