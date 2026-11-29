CREATE OR REPLACE FUNCTION public.go_dispatch_ride_expand_search(p_ride_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_ride public.go_rides%ROWTYPE;
  v_pickup public.geography;
  v_radius integer := 10000;
  v_attempt integer := 0;
  v_offers integer := 0;
  v_pending integer := 0;
  v_actor_role text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_ride
  FROM public.go_rides
  WHERE id = p_ride_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ride not found';
  END IF;

  IF v_ride.passenger_id IS DISTINCT FROM v_uid
     AND NOT public.is_master_admin() THEN
    RAISE EXCEPTION 'Not authorized for this ride' USING ERRCODE = '42501';
  END IF;

  IF v_ride.status <> 'dispatching' OR v_ride.driver_user_id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'ride_id', v_ride.id,
      'status', v_ride.status,
      'driver_user_id', v_ride.driver_user_id,
      'offers_sent', 0,
      'message', 'Ride is no longer waiting for a driver'
    );
  END IF;

  UPDATE public.go_driver_offers
  SET status = 'expired', responded_at = now()
  WHERE ride_id = p_ride_id
    AND status = 'sent'
    AND expires_at <= now();

  SELECT count(*) INTO v_pending
  FROM public.go_driver_offers
  WHERE ride_id = p_ride_id
    AND status = 'sent'
    AND expires_at > now();

  IF v_pending > 0 THEN
    RETURN jsonb_build_object(
      'ride_id', v_ride.id,
      'status', 'dispatching',
      'waiting_for_offers', v_pending,
      'offers_sent', 0,
      'message', 'Waiting for currently offered drivers'
    );
  END IF;

  SELECT public.ST_SetSRID(
    public.ST_MakePoint(rp.longitude::double precision, rp.latitude::double precision),
    4326
  )::public.geography
  INTO v_pickup
  FROM public.ride_route_points rp
  WHERE rp.quote_id = v_ride.quote_id
  ORDER BY rp.sequence_number
  LIMIT 1;

  IF v_pickup IS NULL THEN
    RAISE EXCEPTION 'Ride pickup coordinates are missing';
  END IF;

  SELECT
    coalesce((e.metadata->>'search_radius_m')::integer, 10000),
    coalesce((e.metadata->>'attempt')::integer, 0)
  INTO v_radius, v_attempt
  FROM public.go_ride_events e
  WHERE e.ride_id = p_ride_id
    AND e.event_type = 'dispatch.search_expanded'
  ORDER BY e.created_at DESC
  LIMIT 1;

  IF NOT FOUND THEN
    v_radius := 10000;
    v_attempt := 0;
  END IF;

  v_actor_role := CASE WHEN public.is_master_admin() THEN 'master_admin' ELSE 'passenger' END;

  LOOP
    IF v_radius >= 50000 THEN
      EXIT;
    END IF;

    v_radius := CASE
      WHEN v_radius < 20000 THEN 20000
      WHEN v_radius < 35000 THEN 35000
      ELSE 50000
    END;
    v_attempt := v_attempt + 1;
    v_offers := 0;

    INSERT INTO public.go_driver_offers(
      ride_id, driver_user_id, vehicle_id, status, offered_at, expires_at
    )
    SELECT
      v_ride.id,
      dp.user_id,
      av.id,
      'sent',
      now(),
      now() + interval '45 seconds'
    FROM public.driver_live_locations ll
    JOIN public.driver_profiles dp ON dp.user_id = ll.driver_user_id
    JOIN public.profiles pr
      ON pr.id = dp.user_id
     AND pr.role = 'driver'
     AND pr.account_status = 'active'
    JOIN LATERAL (
      SELECT vv.id
      FROM public.vehicles vv
      WHERE vv.owner_user_id = dp.user_id
        AND vv.approval_status = 'approved'
        AND vv.category_code = v_ride.category_code
      ORDER BY vv.updated_at DESC
      LIMIT 1
    ) av ON true
    WHERE dp.approval_status = 'approved'
      AND dp.work_city_id = v_ride.city_id
      AND ll.is_online = true
      AND ll.location IS NOT NULL
      AND ll.updated_at >= now() - interval '90 seconds'
      AND public.ST_DWithin(ll.location, v_pickup, v_radius)
      AND NOT EXISTS (
        SELECT 1
        FROM public.go_driver_offers previous
        WHERE previous.ride_id = v_ride.id
          AND previous.driver_user_id = dp.user_id
      )
    ORDER BY public.ST_Distance(ll.location, v_pickup) ASC
    LIMIT 10
    ON CONFLICT (ride_id, driver_user_id) DO NOTHING;

    GET DIAGNOSTICS v_offers = ROW_COUNT;

    INSERT INTO public.go_ride_events(
      ride_id, actor_user_id, actor_role, event_type,
      old_status, new_status, note, metadata
    )
    VALUES (
      v_ride.id,
      v_uid,
      v_actor_role,
      'dispatch.search_expanded',
      'dispatching',
      'dispatching',
      'Expanded nearby driver search radius',
      jsonb_build_object(
        'attempt', v_attempt,
        'search_radius_m', v_radius,
        'offers_sent', v_offers
      )
    );

    IF v_offers > 0 THEN
      RETURN jsonb_build_object(
        'ride_id', v_ride.id,
        'status', 'dispatching',
        'attempt', v_attempt,
        'search_radius_m', v_radius,
        'offers_sent', v_offers,
        'message', 'Search expanded and new driver offers sent'
      );
    END IF;
  END LOOP;

  UPDATE public.go_driver_offers
  SET status = 'cancelled', responded_at = now()
  WHERE ride_id = p_ride_id
    AND status = 'sent';

  UPDATE public.go_rides
  SET status = 'no_driver',
      updated_at = now()
  WHERE id = p_ride_id
    AND driver_user_id IS NULL
    AND status = 'dispatching';

  INSERT INTO public.go_ride_events(
    ride_id, actor_user_id, actor_role, event_type,
    old_status, new_status, note, metadata
  )
  VALUES (
    v_ride.id,
    v_uid,
    v_actor_role,
    'dispatch.no_driver_found',
    'dispatching',
    'no_driver',
    'No eligible approved online driver accepted within the expanded search area',
    jsonb_build_object('final_search_radius_m', 50000, 'attempt', v_attempt)
  );

  RETURN jsonb_build_object(
    'ride_id', v_ride.id,
    'status', 'no_driver',
    'offers_sent', 0,
    'final_search_radius_m', 50000,
    'message', 'No driver found after expanding the search area'
  );
END;
$function$
