CREATE OR REPLACE FUNCTION public.go_master_admin_list_admin_memberships()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_master_admin() THEN
    RAISE EXCEPTION 'MASTER ADMIN required' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(jsonb_agg(
    jsonb_build_object(
      'membership_id', m.id,
      'user_id', m.user_id,
      'full_name', p.full_name,
      'email', p.email,
      'phone', p.phone,
      'account_status', p.account_status,
      'scope_type', m.scope_type,
      'country_id', m.country_id,
      'country_name', co.name,
      'region_id', m.region_id,
      'region_name', rg.name,
      'city_id', m.city_id,
      'city_name', ci.name,
      'permissions', m.permissions,
      'is_active', m.is_active,
      'valid_from', m.valid_from,
      'valid_until', m.valid_until,
      'revoked_at', m.revoked_at,
      'reason', m.reason,
      'created_at', m.created_at
    )
    ORDER BY p.full_name, m.created_at DESC
  ), '[]'::jsonb)
  INTO v_result
  FROM private.go_admin_memberships m
  JOIN public.profiles p ON p.id = m.user_id
  LEFT JOIN public.countries co ON co.id = m.country_id
  LEFT JOIN public.regions rg ON rg.id = m.region_id
  LEFT JOIN public.cities ci ON ci.id = m.city_id;

  RETURN coalesce(v_result, '[]'::jsonb);
END;
$function$;

REVOKE ALL ON FUNCTION public.go_master_admin_list_admin_memberships() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.go_master_admin_list_admin_memberships() TO authenticated;
