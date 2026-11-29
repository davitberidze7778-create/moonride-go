CREATE OR REPLACE FUNCTION private.go_dispatch_ride_expansion_cron()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_original_sub text := pg_catalog.current_setting('request.jwt.claim.sub', true);
  v_ride record;
  v_error text;
BEGIN
  FOR v_ride IN
    SELECT r.id, r.passenger_id
    FROM public.go_rides r
    WHERE r.status = 'dispatching'
      AND r.driver_user_id IS NULL
    ORDER BY r.requested_at
  LOOP
    BEGIN
      PERFORM pg_catalog.set_config('request.jwt.claim.sub', v_ride.passenger_id::text, true);
      PERFORM public.go_dispatch_ride_expand_search(v_ride.id);
    EXCEPTION WHEN OTHERS THEN
      v_error := SQLERRM;
      PERFORM pg_catalog.set_config('request.jwt.claim.sub', coalesce(v_original_sub, ''), true);
      INSERT INTO public.go_ride_events(
        ride_id, actor_user_id, actor_role, event_type,
        old_status, new_status, note, metadata
      )
      VALUES (
        v_ride.id, NULL, 'system', 'dispatch.retry_failed',
        'dispatching', 'dispatching', pg_catalog.left(v_error, 500),
        jsonb_build_object('source', 'pg_cron')
      );
    END;
    PERFORM pg_catalog.set_config('request.jwt.claim.sub', coalesce(v_original_sub, ''), true);
  END LOOP;
END;
$function$;

REVOKE ALL ON FUNCTION private.go_dispatch_ride_expansion_cron() FROM PUBLIC, anon, authenticated;
