CREATE OR REPLACE FUNCTION private.go_admin_has_permission(
  p_permission text,
  p_city_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT CASE
    WHEN auth.uid() IS NULL OR p_city_id IS NULL OR p_permission IS NULL THEN false
    WHEN public.is_master_admin() THEN true
    ELSE EXISTS (
      SELECT 1
      FROM public.profiles p
      JOIN private.go_admin_memberships m ON m.user_id = p.id
      JOIN public.cities c ON c.id = p_city_id
      JOIN public.regions r ON r.id = c.region_id
      WHERE p.id = (SELECT auth.uid())
        AND p.role = 'admin'
        AND p.account_status = 'active'
        AND m.is_active = true
        AND m.revoked_at IS NULL
        AND m.valid_from <= now()
        AND (m.valid_until IS NULL OR m.valid_until > now())
        AND p_permission = ANY(m.permissions)
        AND (
          (m.scope_type = 'city' AND m.city_id = c.id)
          OR (m.scope_type = 'region' AND m.region_id = c.region_id)
          OR (m.scope_type = 'country' AND m.country_id = r.country_id)
        )
    )
  END;
$function$;

CREATE OR REPLACE FUNCTION public.go_admin_get_scoped_dashboard(p_city_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.go_admin_has_permission('dashboard.read', p_city_id) THEN
    RAISE EXCEPTION 'Dashboard access denied for this city' USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_build_object(
    'city_id', c.id,
    'city_name', c.name,
    'currency_code', co.currency_code,
    'counts', jsonb_build_object(
      'passengers', (
        SELECT count(DISTINCT r.passenger_id)
        FROM public.go_rides r
        WHERE r.city_id = c.id
      ),
      'drivers', (
        SELECT count(*)
        FROM public.driver_profiles d
        WHERE d.work_city_id = c.id
      ),
      'approved_drivers', (
        SELECT count(*)
        FROM public.driver_profiles d
        JOIN public.profiles p ON p.id = d.user_id
        WHERE d.work_city_id = c.id
          AND d.approval_status = 'approved'
          AND p.account_status = 'active'
      ),
      'online_drivers', (
        SELECT count(*)
        FROM public.driver_live_locations l
        JOIN public.driver_profiles d ON d.user_id = l.driver_user_id
        WHERE d.work_city_id = c.id
          AND l.is_online = true
          AND l.updated_at >= now() - interval '120 seconds'
      ),
      'vehicles', (
        SELECT count(*)
        FROM public.vehicles v
        JOIN public.driver_profiles d ON d.user_id = v.owner_user_id
        WHERE d.work_city_id = c.id
      ),
      'active_rides', (
        SELECT count(*)
        FROM public.go_rides r
        WHERE r.city_id = c.id
          AND r.status NOT IN ('completed', 'cancelled', 'expired')
      ),
      'waiting_requests', (
        SELECT count(*)
        FROM public.go_rides r
        WHERE r.city_id = c.id
          AND r.status IN ('requested', 'searching_driver')
      )
    ),
    'generated_at', now()
  )
  INTO v_result
  FROM public.cities c
  JOIN public.regions rg ON rg.id = c.region_id
  JOIN public.countries co ON co.id = rg.country_id
  WHERE c.id = p_city_id;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'City not found';
  END IF;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.go_admin_get_scoped_rides(
  p_city_id uuid,
  p_limit integer DEFAULT 50
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_result jsonb;
  v_limit integer := greatest(1, least(coalesce(p_limit, 50), 200));
BEGIN
  IF NOT private.go_admin_has_permission('rides.read', p_city_id) THEN
    RAISE EXCEPTION 'Ride access denied for this city' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(jsonb_agg(x.item ORDER BY x.requested_at DESC), '[]'::jsonb)
  INTO v_result
  FROM (
    SELECT
      r.requested_at,
      jsonb_build_object(
        'id', r.id,
        'status', r.status,
        'category_code', r.category_code,
        'pickup_address', r.pickup_address,
        'dropoff_address', r.dropoff_address,
        'fare_amount', r.fare_amount,
        'currency_code', r.currency_code,
        'payment_method', r.payment_method,
        'payment_status', r.payment_status,
        'requested_at', r.requested_at,
        'passenger_name', pp.full_name,
        'driver_name', dp.full_name,
        'vehicle_plate', v.plate_number
      ) AS item
    FROM public.go_rides r
    LEFT JOIN public.profiles pp ON pp.id = r.passenger_id
    LEFT JOIN public.profiles dp ON dp.id = r.driver_user_id
    LEFT JOIN public.vehicles v ON v.id = r.vehicle_id
    WHERE r.city_id = p_city_id
    ORDER BY r.requested_at DESC
    LIMIT v_limit
  ) x;
  RETURN coalesce(v_result, '[]'::jsonb);
END;
$function$;

CREATE OR REPLACE FUNCTION public.go_admin_get_scoped_drivers(
  p_city_id uuid,
  p_limit integer DEFAULT 100
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_result jsonb;
  v_limit integer := greatest(1, least(coalesce(p_limit, 100), 200));
BEGIN
  IF NOT private.go_admin_has_permission('drivers.read', p_city_id) THEN
    RAISE EXCEPTION 'Driver access denied for this city' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(jsonb_agg(x.item ORDER BY x.full_name), '[]'::jsonb)
  INTO v_result
  FROM (
    SELECT
      p.full_name,
      jsonb_build_object(
        'user_id', d.user_id,
        'full_name', p.full_name,
        'email', p.email,
        'phone', p.phone,
        'approval_status', d.approval_status,
        'account_status', p.account_status,
        'work_city_id', d.work_city_id,
        'is_online', coalesce(l.is_online, false)
          AND l.updated_at >= now() - interval '120 seconds',
        'last_location_update', l.updated_at,
        'vehicle_make', v.make,
        'vehicle_model', v.model,
        'vehicle_plate', v.plate_number,
        'vehicle_status', v.approval_status
      ) AS item
    FROM public.driver_profiles d
    JOIN public.profiles p ON p.id = d.user_id
    LEFT JOIN public.driver_live_locations l ON l.driver_user_id = d.user_id
    LEFT JOIN LATERAL (
      SELECT vv.make, vv.model, vv.plate_number, vv.approval_status
      FROM public.vehicles vv
      WHERE vv.owner_user_id = d.user_id
      ORDER BY vv.updated_at DESC
      LIMIT 1
    ) v ON true
    WHERE d.work_city_id = p_city_id
    ORDER BY p.full_name
    LIMIT v_limit
  ) x;
  RETURN coalesce(v_result, '[]'::jsonb);
END;
$function$;

CREATE OR REPLACE FUNCTION public.go_admin_get_scoped_passengers(
  p_city_id uuid,
  p_limit integer DEFAULT 100
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_result jsonb;
  v_limit integer := greatest(1, least(coalesce(p_limit, 100), 200));
BEGIN
  IF NOT private.go_admin_has_permission('passengers.read', p_city_id) THEN
    RAISE EXCEPTION 'Passenger access denied for this city' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(jsonb_agg(x.item ORDER BY x.last_ride_at DESC), '[]'::jsonb)
  INTO v_result
  FROM (
    SELECT
      stats.last_ride_at,
      jsonb_build_object(
        'user_id', p.id,
        'full_name', p.full_name,
        'email', p.email,
        'phone', p.phone,
        'account_status', p.account_status,
        'ride_count', stats.ride_count,
        'last_ride_at', stats.last_ride_at
      ) AS item
    FROM (
      SELECT passenger_id, count(*) AS ride_count, max(requested_at) AS last_ride_at
      FROM public.go_rides
      WHERE city_id = p_city_id
      GROUP BY passenger_id
      ORDER BY max(requested_at) DESC
      LIMIT v_limit
    ) stats
    JOIN public.profiles p ON p.id = stats.passenger_id
    WHERE p.role = 'passenger'
  ) x;
  RETURN coalesce(v_result, '[]'::jsonb);
END;
$function$;

CREATE OR REPLACE FUNCTION public.go_admin_get_scoped_vehicles(
  p_city_id uuid,
  p_limit integer DEFAULT 100
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_result jsonb;
  v_limit integer := greatest(1, least(coalesce(p_limit, 100), 200));
BEGIN
  IF NOT private.go_admin_has_permission('vehicles.read', p_city_id) THEN
    RAISE EXCEPTION 'Vehicle access denied for this city' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(jsonb_agg(x.item ORDER BY x.plate_number), '[]'::jsonb)
  INTO v_result
  FROM (
    SELECT
      v.plate_number,
      jsonb_build_object(
        'id', v.id,
        'owner_user_id', v.owner_user_id,
        'driver_name', p.full_name,
        'make', v.make,
        'model', v.model,
        'year', v.year,
        'color', v.color,
        'plate_number', v.plate_number,
        'category_code', v.category_code,
        'passenger_capacity', v.passenger_capacity,
        'approval_status', v.approval_status
      ) AS item
    FROM public.vehicles v
    JOIN public.driver_profiles d ON d.user_id = v.owner_user_id
    JOIN public.profiles p ON p.id = v.owner_user_id
    WHERE d.work_city_id = p_city_id
    ORDER BY v.plate_number
    LIMIT v_limit
  ) x;
  RETURN coalesce(v_result, '[]'::jsonb);
END;
$function$;

CREATE OR REPLACE FUNCTION public.go_admin_get_scoped_live_drivers(p_city_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT private.go_admin_has_permission('dispatch.read', p_city_id) THEN
    RAISE EXCEPTION 'Live dispatch map access denied for this city' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(jsonb_agg(
    jsonb_build_object(
      'driver_user_id', l.driver_user_id,
      'full_name', p.full_name,
      'latitude', ST_Y(l.location::geometry),
      'longitude', ST_X(l.location::geometry),
      'heading_deg', l.heading_deg,
      'speed_mps', l.speed_mps,
      'accuracy_m', l.accuracy_m,
      'updated_at', l.updated_at,
      'vehicle_id', l.active_vehicle_id,
      'plate_number', v.plate_number
    )
    ORDER BY l.updated_at DESC
  ), '[]'::jsonb)
  INTO v_result
  FROM public.driver_live_locations l
  JOIN public.driver_profiles d ON d.user_id = l.driver_user_id
  JOIN public.profiles p ON p.id = l.driver_user_id
  LEFT JOIN public.vehicles v ON v.id = l.active_vehicle_id
  WHERE d.work_city_id = p_city_id
    AND l.is_online = true
    AND l.updated_at >= now() - interval '120 seconds';

  RETURN coalesce(v_result, '[]'::jsonb);
END;
$function$;

REVOKE ALL ON FUNCTION public.go_admin_get_scoped_dashboard(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.go_admin_get_scoped_rides(uuid, integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.go_admin_get_scoped_drivers(uuid, integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.go_admin_get_scoped_passengers(uuid, integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.go_admin_get_scoped_vehicles(uuid, integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.go_admin_get_scoped_live_drivers(uuid) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.go_admin_get_scoped_dashboard(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.go_admin_get_scoped_rides(uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.go_admin_get_scoped_drivers(uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.go_admin_get_scoped_passengers(uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.go_admin_get_scoped_vehicles(uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.go_admin_get_scoped_live_drivers(uuid) TO authenticated;
