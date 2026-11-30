-- MOONRIDE GO ride-rating permission and integrity checks
-- Run only after 2026-11-30-ride-ratings.sql in staging.
do $checks$
begin
  if not (select relrowsecurity from pg_class where oid='public.go_ride_ratings'::regclass) then
    raise exception 'FAIL: RLS must be enabled';
  end if;
  if has_table_privilege('anon','public.go_ride_ratings','select')
     or has_table_privilege('anon','public.go_ride_ratings','insert')
     or has_table_privilege('authenticated','public.go_ride_ratings','insert')
     or has_table_privilege('authenticated','public.go_ride_ratings','update')
     or has_table_privilege('authenticated','public.go_ride_ratings','delete') then
    raise exception 'FAIL: rating table direct write must be denied; anon access must be denied';
  end if;
  if not has_table_privilege('authenticated','public.go_ride_ratings','select') then
    raise exception 'FAIL: authenticated SELECT grant is required for RLS-scoped reads';
  end if;
  if not has_function_privilege('authenticated','public.go_submit_ride_rating(uuid,integer,text)','execute')
     or has_function_privilege('anon','public.go_submit_ride_rating(uuid,integer,text)','execute') then
    raise exception 'FAIL: rating RPC grants are incorrect';
  end if;
  raise notice 'PASS: rating RLS and grants are configured.';
end
$checks$;

-- Manual negative tests with two staging accounts and one completed ride:
-- A. Passenger A rates their completed ride: succeeds once.
-- B. Passenger A submits a second rating for same ride: unique violation / already rated.
-- C. Passenger B submits rating for A's ride: 42501 Ride does not belong to this account.
-- D. Passenger A rates a non-completed ride: 42501 Only completed rides can be rated.
-- E. Driver assigned to completed ride rates passenger: succeeds once.
-- F. Unassigned driver rates ride: 42501 Ride does not belong to this account.
-- G. Client direct INSERT/UPDATE/DELETE on go_ride_ratings: permission denied.
-- H. Anonymous RPC call: permission denied.
-- I. rating values 0 and 6, and comments >1000 chars: rejected.
