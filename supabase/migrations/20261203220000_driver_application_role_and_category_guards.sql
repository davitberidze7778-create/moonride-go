CREATE OR REPLACE FUNCTION public.go_submit_driver_application(
  p_first_name text,
  p_last_name text,
  p_birth_year smallint,
  p_work_city_id uuid,
  p_license_number text,
  p_permit_number text DEFAULT NULL::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_status text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = v_uid
      AND p.role = 'driver'
      AND p.account_status = 'active'
  ) THEN
    RAISE EXCEPTION 'Active driver account required' USING ERRCODE='42501';
  END IF;

  IF length(btrim(coalesce(p_first_name,''))) < 2
     OR length(btrim(coalesce(p_last_name,''))) < 2 THEN
    RAISE EXCEPTION 'Legal first and last name are required';
  END IF;

  IF p_birth_year IS NOT NULL
     AND (p_birth_year < 1900 OR p_birth_year > extract(year from now())::int - 18) THEN
    RAISE EXCEPTION 'Driver must be at least 18 years old';
  END IF;

  IF p_work_city_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cities c
    WHERE c.id = p_work_city_id
      AND c.is_active
      AND c.service_enabled
  ) THEN
    RAISE EXCEPTION 'Selected work city is not active';
  END IF;

  INSERT INTO public.driver_profiles(
    user_id, legal_first_name, legal_last_name, birth_year,
    work_city_id, license_number, permit_number, approval_status
  )
  VALUES(
    v_uid, btrim(p_first_name), btrim(p_last_name), p_birth_year,
    p_work_city_id, nullif(btrim(coalesce(p_license_number,'')), ''),
    nullif(btrim(coalesce(p_permit_number,'')), ''), 'pending'
  )
  ON CONFLICT(user_id) DO UPDATE SET
    legal_first_name = EXCLUDED.legal_first_name,
    legal_last_name = EXCLUDED.legal_last_name,
    birth_year = EXCLUDED.birth_year,
    work_city_id = EXCLUDED.work_city_id,
    license_number = EXCLUDED.license_number,
    permit_number = EXCLUDED.permit_number,
    approval_status = CASE
      WHEN public.driver_profiles.approval_status = 'approved' THEN 'approved'
      ELSE 'pending'
    END,
    updated_at = now()
  RETURNING approval_status INTO v_status;

  RETURN jsonb_build_object('user_id', v_uid, 'approval_status', v_status);
END
$function$;

CREATE OR REPLACE FUNCTION public.go_submit_vehicle_application(
  p_make text,
  p_model text,
  p_year integer,
  p_color text,
  p_plate_number text,
  p_category_code text,
  p_passenger_capacity integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_vehicle_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = v_uid
      AND p.role = 'driver'
      AND p.account_status = 'active'
  ) THEN
    RAISE EXCEPTION 'Active driver account required' USING ERRCODE='42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.driver_profiles dp WHERE dp.user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'Driver application is required first';
  END IF;

  IF length(btrim(coalesce(p_make,''))) < 2
     OR length(btrim(coalesce(p_model,''))) < 1
     OR length(btrim(coalesce(p_plate_number,''))) < 3 THEN
    RAISE EXCEPTION 'Vehicle make, model and plate number are required';
  END IF;

  IF p_year < 1950 OR p_year > extract(year from now())::int + 1 THEN
    RAISE EXCEPTION 'Invalid vehicle year';
  END IF;

  IF p_passenger_capacity < 1 OR p_passenger_capacity > 20 THEN
    RAISE EXCEPTION 'Invalid passenger capacity';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.vehicle_categories c
    WHERE c.code = p_category_code
      AND c.is_active = true
      AND c.code IN (
        'ECONOM_GO',
        'ECONOM_PLUS_GO',
        'COMFORT_GO',
        'COMFORT_PLUS_GO',
        'XL_GO',
        'PREMIUM_GO'
      )
  ) THEN
    RAISE EXCEPTION 'Select one of the six supported MOONRIDE GO vehicle categories';
  END IF;

  INSERT INTO public.vehicles(
    owner_user_id, make, model, year, color, plate_number,
    category_code, passenger_capacity, approval_status
  )
  VALUES(
    v_uid, btrim(p_make), btrim(p_model), p_year,
    nullif(btrim(coalesce(p_color,'')), ''),
    upper(btrim(p_plate_number)), p_category_code,
    p_passenger_capacity, 'pending'
  )
  RETURNING id INTO v_vehicle_id;

  RETURN jsonb_build_object(
    'vehicle_id', v_vehicle_id,
    'approval_status', 'pending'
  );
END
$function$;
