-- MOONRIDE GO SOS + Support checks
-- Run only AFTER the draft migration is reviewed and applied to a development project.
-- Read-only assertions. No production data is written.

do $checks$
declare
  v_enabled boolean;
begin
  select c.relrowsecurity into v_enabled
  from pg_class c
  where c.oid = 'public.go_sos_alerts'::regclass;
  if coalesce(v_enabled,false) is not true then
    raise exception 'FAIL: go_sos_alerts must have RLS enabled';
  end if;

  select c.relrowsecurity into v_enabled
  from pg_class c
  where c.oid = 'public.go_support_tickets'::regclass;
  if coalesce(v_enabled,false) is not true then
    raise exception 'FAIL: go_support_tickets must have RLS enabled';
  end if;

  select c.relrowsecurity into v_enabled
  from pg_class c
  where c.oid = 'public.go_support_messages'::regclass;
  if coalesce(v_enabled,false) is not true then
    raise exception 'FAIL: go_support_messages must have RLS enabled';
  end if;

  if not has_table_privilege('authenticated','public.go_sos_alerts','select')
     or not has_table_privilege('authenticated','public.go_support_tickets','select')
     or not has_table_privilege('authenticated','public.go_support_messages','select') then
    raise exception 'FAIL: authenticated users need SELECT privileges subject to RLS';
  end if;

  if has_table_privilege('anon','public.go_sos_alerts','select')
     or has_table_privilege('anon','public.go_support_tickets','select')
     or has_table_privilege('anon','public.go_support_messages','select') then
    raise exception 'FAIL: anon must not read SOS or support data';
  end if;

  if has_table_privilege('authenticated','public.go_sos_alerts','insert')
     or has_table_privilege('authenticated','public.go_sos_alerts','update')
     or has_table_privilege('authenticated','public.go_sos_alerts','delete')
     or has_table_privilege('authenticated','public.go_support_tickets','insert')
     or has_table_privilege('authenticated','public.go_support_tickets','update')
     or has_table_privilege('authenticated','public.go_support_tickets','delete')
     or has_table_privilege('authenticated','public.go_support_messages','insert')
     or has_table_privilege('authenticated','public.go_support_messages','update')
     or has_table_privilege('authenticated','public.go_support_messages','delete') then
    raise exception 'FAIL: app clients must write only through guarded RPC functions';
  end if;

  if has_function_privilege('anon',
       'public.go_create_sos_alert(uuid,double precision,double precision,text)','execute')
     or has_function_privilege('anon',
       'public.go_create_support_ticket(text,text,text,uuid)','execute')
     or has_function_privilege('anon',
       'public.go_add_support_message(uuid,text,boolean)','execute')
     or has_function_privilege('anon',
       'public.go_admin_set_sos_status(uuid,text,text)','execute') then
    raise exception 'FAIL: anon must not execute SOS/support RPC functions';
  end if;

  if not has_function_privilege('authenticated',
       'public.go_create_sos_alert(uuid,double precision,double precision,text)','execute')
     or not has_function_privilege('authenticated',
       'public.go_create_support_ticket(text,text,text,uuid)','execute')
     or not has_function_privilege('authenticated',
       'public.go_add_support_message(uuid,text,boolean)','execute')
     or not has_function_privilege('authenticated',
       'public.go_admin_set_sos_status(uuid,text,text)','execute') then
    raise exception 'FAIL: authenticated RPC grants are incomplete';
  end if;

  if not public.go_is_feature_enabled('safety.sos') then
    raise exception 'FAIL: current SOS feature flag is off; the SOS UI must not be released as active';
  end if;

  raise notice 'PASS: RLS, client table privileges, RPC grants, and SOS feature flag are configured.';
end
$checks$;

-- Confirm the user-facing Realtime tables are included in the publication.
select tablename
from pg_publication_tables
where pubname = 'supabase_realtime'
  and schemaname = 'public'
  and tablename in ('go_sos_alerts','go_support_tickets','go_support_messages')
order by tablename;

-- Cross-user isolation is a required manual negative test with two real test accounts:
-- 1) Create one ticket/SOS as TEST_USER_A.
-- 2) Set the session JWT to TEST_USER_B and query the rows:
--      select * from public.go_sos_alerts;
--      select * from public.go_support_tickets;
--      select * from public.go_support_messages;
--    Expected: TEST_USER_B sees none of TEST_USER_A's records.
-- 3) As TEST_USER_B call go_add_support_message with A's ticket UUID:
--    Expected: SQLSTATE 42501 / "Support ticket belongs to another account".
-- 4) As a passenger/driver call go_admin_set_sos_status:
--    Expected: SQLSTATE 42501 / "MASTER ADMIN required".
-- 5) As TEST_USER_A call go_create_support_ticket using a ride owned by TEST_USER_B:
--    Expected: SQLSTATE 42501 / "Ride is not associated with this account".
