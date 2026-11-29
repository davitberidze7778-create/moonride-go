CREATE OR REPLACE FUNCTION public.go_get_my_driver_presence()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.driver_profiles d
    JOIN public.profiles p ON p.id = d.user_id
    WHERE d.user_id = v_uid
      AND p.role = 'driver'
      AND p.account_status = 'active'
  ) THEN
    RAISE EXCEPTION 'Active driver account required' USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_build_object(
    'driver_user_id', l.driver_user_id,
    'latitude', CASE WHEN l.location IS NULL THEN NULL ELSE public.ST_Y(l.location::public.geometry) END,
    'longitude', CASE WHEN l.location IS NULL THEN NULL ELSE public.ST_X(l.location::public.geometry) END,
    'is_online', l.is_online,
    'accuracy_m', l.accuracy_m,
    'heading_deg', l.heading_deg,
    'speed_mps', l.speed_mps,
    'active_vehicle_id', l.active_vehicle_id,
    'updated_at', l.updated_at
  )
  INTO v_result
  FROM public.driver_live_locations l
  WHERE l.driver_user_id = v_uid;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.go_get_my_driver_presence() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.go_get_my_driver_presence() TO authenticated;
