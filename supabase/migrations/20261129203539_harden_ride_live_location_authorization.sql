CREATE OR REPLACE FUNCTION public.go_get_ride_driver_live_location(p_ride_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_ride public.go_rides%ROWTYPE;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_ride
  FROM public.go_rides
  WHERE id = p_ride_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ride not found';
  END IF;

  IF v_ride.passenger_id IS DISTINCT FROM v_uid
     AND v_ride.driver_user_id IS DISTINCT FROM v_uid
     AND NOT public.is_master_admin() THEN
    RAISE EXCEPTION 'Not authorized for this ride' USING ERRCODE = '42501';
  END IF;

  IF v_ride.status NOT IN ('accepted', 'driver_arriving', 'arrived', 'in_progress')
     OR v_ride.driver_user_id IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT jsonb_build_object(
    'ride_id', v_ride.id,
    'driver_user_id', l.driver_user_id,
    'driver_name', p.full_name,
    'vehicle_plate', v.plate_number,
    'latitude', public.ST_Y(l.location::public.geometry),
    'longitude', public.ST_X(l.location::public.geometry),
    'heading_deg', l.heading_deg,
    'speed_mps', l.speed_mps,
    'accuracy_m', l.accuracy_m,
    'updated_at', l.updated_at,
    'is_fresh', l.updated_at >= now() - interval '90 seconds'
  )
  INTO v_result
  FROM public.driver_live_locations l
  JOIN public.profiles p ON p.id = l.driver_user_id
  LEFT JOIN LATERAL (
    SELECT vv.plate_number
    FROM public.vehicles vv
    WHERE vv.owner_user_id = l.driver_user_id
      AND vv.approval_status = 'approved'
    ORDER BY vv.updated_at DESC
    LIMIT 1
  ) v ON true
  WHERE l.driver_user_id = v_ride.driver_user_id
    AND l.location IS NOT NULL
    AND l.updated_at >= now() - interval '90 seconds';

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.go_get_ride_driver_live_location(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.go_get_ride_driver_live_location(uuid) TO authenticated;
