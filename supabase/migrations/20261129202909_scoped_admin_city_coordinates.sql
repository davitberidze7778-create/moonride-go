CREATE OR REPLACE FUNCTION public.go_admin_my_scoped_cities()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN '[]'::jsonb
    ELSE COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', c.id,
          'name', c.name,
          'latitude', c.latitude,
          'longitude', c.longitude,
          'region_id', r.id,
          'region_name', r.name,
          'country_id', co.id,
          'country_name', co.name,
          'currency_code', co.currency_code,
          'timezone', coalesce(c.timezone, r.timezone, co.default_timezone)
        )
        ORDER BY co.name, r.name, c.name
      )
      FROM public.cities c
      JOIN public.regions r ON r.id = c.region_id
      JOIN public.countries co ON co.id = r.country_id
      WHERE c.is_active = true
        AND private.go_admin_has_permission('dashboard.read', c.id)
    ), '[]'::jsonb)
  END;
$function$;

REVOKE ALL ON FUNCTION public.go_admin_my_scoped_cities() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.go_admin_my_scoped_cities() TO authenticated;
