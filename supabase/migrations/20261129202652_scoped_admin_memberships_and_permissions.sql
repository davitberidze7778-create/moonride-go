-- Scoped Operations Admin membership model.
-- Master Admin remains global; this migration does not broaden existing RLS or RPC access.

ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_role_check;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_role_check
  CHECK (role = ANY (ARRAY['passenger'::text, 'driver'::text, 'admin'::text, 'master_admin'::text]));

CREATE SCHEMA IF NOT EXISTS private;

CREATE TABLE IF NOT EXISTS private.go_admin_memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  scope_type text NOT NULL CHECK (scope_type IN ('country', 'region', 'city')),
  country_id uuid NOT NULL REFERENCES public.countries(id),
  region_id uuid REFERENCES public.regions(id),
  city_id uuid REFERENCES public.cities(id),
  permissions text[] NOT NULL DEFAULT ARRAY[]::text[],
  is_active boolean NOT NULL DEFAULT true,
  valid_from timestamptz NOT NULL DEFAULT now(),
  valid_until timestamptz,
  created_by uuid REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  revoked_by uuid REFERENCES public.profiles(id),
  revoked_at timestamptz,
  reason text,
  CONSTRAINT go_admin_memberships_scope_shape_check CHECK (
    (scope_type = 'country' AND region_id IS NULL AND city_id IS NULL)
    OR (scope_type = 'region' AND region_id IS NOT NULL AND city_id IS NULL)
    OR (scope_type = 'city' AND region_id IS NOT NULL AND city_id IS NOT NULL)
  ),
  CONSTRAINT go_admin_memberships_validity_check CHECK (
    valid_until IS NULL OR valid_until > valid_from
  )
);

CREATE INDEX IF NOT EXISTS go_admin_memberships_user_active_idx
  ON private.go_admin_memberships (user_id, is_active, valid_from, valid_until);

CREATE INDEX IF NOT EXISTS go_admin_memberships_country_scope_idx
  ON private.go_admin_memberships (country_id, region_id, city_id)
  WHERE is_active = true AND revoked_at IS NULL;

ALTER TABLE private.go_admin_memberships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.go_admin_memberships FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.go_admin_membership_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  membership_id uuid REFERENCES private.go_admin_memberships(id) ON DELETE SET NULL,
  target_user_id uuid NOT NULL REFERENCES public.profiles(id),
  actor_user_id uuid NOT NULL REFERENCES public.profiles(id),
  action text NOT NULL CHECK (action IN ('assigned', 'updated', 'revoked')),
  scope_type text NOT NULL,
  country_id uuid,
  region_id uuid,
  city_id uuid,
  permissions text[] NOT NULL DEFAULT ARRAY[]::text[],
  reason text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.go_admin_membership_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.go_admin_membership_audit FROM PUBLIC, anon, authenticated;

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

GRANT USAGE ON SCHEMA private TO authenticated;
REVOKE ALL ON FUNCTION private.go_admin_has_permission(text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.go_admin_has_permission(text, uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.go_admin_my_memberships()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT CASE
    WHEN auth.uid() IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = (SELECT auth.uid())
        AND p.role = 'admin'
        AND p.account_status = 'active'
    ) THEN '[]'::jsonb
    ELSE COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', m.id,
          'scope_type', m.scope_type,
          'country_id', m.country_id,
          'country_name', co.name,
          'region_id', m.region_id,
          'region_name', rg.name,
          'city_id', m.city_id,
          'city_name', ci.name,
          'permissions', m.permissions,
          'valid_from', m.valid_from,
          'valid_until', m.valid_until
        )
        ORDER BY m.created_at
      )
      FROM private.go_admin_memberships m
      LEFT JOIN public.countries co ON co.id = m.country_id
      LEFT JOIN public.regions rg ON rg.id = m.region_id
      LEFT JOIN public.cities ci ON ci.id = m.city_id
      WHERE m.user_id = (SELECT auth.uid())
        AND m.is_active = true
        AND m.revoked_at IS NULL
        AND m.valid_from <= now()
        AND (m.valid_until IS NULL OR m.valid_until > now())
    ), '[]'::jsonb)
  END;
$function$;

REVOKE ALL ON FUNCTION public.go_admin_my_memberships() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.go_admin_my_memberships() TO authenticated;

CREATE OR REPLACE FUNCTION public.go_master_admin_assign_admin_scope(
  p_user_id uuid,
  p_scope_type text,
  p_country_id uuid,
  p_region_id uuid DEFAULT NULL,
  p_city_id uuid DEFAULT NULL,
  p_permissions text[] DEFAULT ARRAY[]::text[],
  p_valid_until timestamptz DEFAULT NULL,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_role text;
  v_status text;
  v_country_id uuid;
  v_region_id uuid;
  v_city_id uuid;
  v_membership_id uuid;
  v_action text;
  v_allowed_permissions text[] := ARRAY[
    'dashboard.read',
    'passengers.read', 'passengers.manage_status',
    'drivers.read', 'drivers.review',
    'vehicles.read', 'vehicles.review',
    'rides.read', 'rides.cancel', 'rides.reassign',
    'dispatch.read', 'dispatch.manage',
    'tariffs.read', 'tariffs.manage',
    'zones.read', 'zones.manage',
    'support.read', 'support.manage',
    'incidents.read', 'incidents.manage',
    'finance.read',
    'payouts.read', 'payouts.review',
    'vouchers.read', 'vouchers.manage',
    'feature_flags.read'
  ];
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_master_admin() THEN
    RAISE EXCEPTION 'MASTER ADMIN required' USING ERRCODE = '42501';
  END IF;

  IF p_user_id IS NULL OR p_scope_type NOT IN ('country', 'region', 'city') THEN
    RAISE EXCEPTION 'Valid admin user and scope are required';
  END IF;

  IF p_permissions IS NULL
     OR cardinality(p_permissions) = 0
     OR NOT (p_permissions <@ v_allowed_permissions) THEN
    RAISE EXCEPTION 'Permission list is empty or contains an unsupported permission';
  END IF;

  IF (SELECT count(*) FROM unnest(p_permissions) AS x)
     <> (SELECT count(DISTINCT x) FROM unnest(p_permissions) AS x) THEN
    RAISE EXCEPTION 'Duplicate permissions are not allowed';
  END IF;

  IF p_valid_until IS NOT NULL AND p_valid_until <= now() THEN
    RAISE EXCEPTION 'Admin membership expiry must be in the future';
  END IF;

  SELECT role, account_status
    INTO v_role, v_status
  FROM public.profiles
  WHERE id = p_user_id
  FOR UPDATE;

  IF NOT FOUND OR v_status <> 'active' THEN
    RAISE EXCEPTION 'Target account is missing or suspended';
  END IF;

  IF v_role NOT IN ('passenger', 'admin') THEN
    RAISE EXCEPTION 'Only a separate passenger account can be promoted to scoped admin';
  END IF;

  IF p_scope_type = 'country' THEN
    SELECT id INTO v_country_id
    FROM public.countries
    WHERE id = p_country_id AND is_active = true;
    IF v_country_id IS NULL THEN
      RAISE EXCEPTION 'Active country not found';
    END IF;
    v_region_id := NULL;
    v_city_id := NULL;
  ELSIF p_scope_type = 'region' THEN
    SELECT country_id INTO v_country_id
    FROM public.regions
    WHERE id = p_region_id AND is_active = true;
    IF v_country_id IS NULL OR v_country_id IS DISTINCT FROM p_country_id THEN
      RAISE EXCEPTION 'Region does not belong to the selected active country';
    END IF;
    v_region_id := p_region_id;
    v_city_id := NULL;
  ELSE
    SELECT r.country_id, c.region_id
      INTO v_country_id, v_region_id
    FROM public.cities c
    JOIN public.regions r ON r.id = c.region_id
    WHERE c.id = p_city_id
      AND c.is_active = true
      AND r.is_active = true;
    IF v_country_id IS NULL
       OR v_country_id IS DISTINCT FROM p_country_id
       OR v_region_id IS DISTINCT FROM p_region_id THEN
      RAISE EXCEPTION 'City does not belong to the selected active region and country';
    END IF;
    v_city_id := p_city_id;
  END IF;

  SELECT id INTO v_membership_id
  FROM private.go_admin_memberships
  WHERE user_id = p_user_id
    AND scope_type = p_scope_type
    AND country_id = v_country_id
    AND region_id IS NOT DISTINCT FROM v_region_id
    AND city_id IS NOT DISTINCT FROM v_city_id
    AND is_active = true
    AND revoked_at IS NULL
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF v_role = 'passenger' THEN
    UPDATE public.profiles SET role = 'admin' WHERE id = p_user_id;
  END IF;

  IF v_membership_id IS NULL THEN
    INSERT INTO private.go_admin_memberships (
      user_id, scope_type, country_id, region_id, city_id,
      permissions, is_active, valid_from, valid_until, created_by, reason
    )
    VALUES (
      p_user_id, p_scope_type, v_country_id, v_region_id, v_city_id,
      p_permissions, true, now(), p_valid_until, auth.uid(),
      nullif(btrim(coalesce(p_reason, '')), '')
    )
    RETURNING id INTO v_membership_id;
    v_action := 'assigned';
  ELSE
    UPDATE private.go_admin_memberships
    SET permissions = p_permissions,
        valid_until = p_valid_until,
        updated_at = now(),
        reason = nullif(btrim(coalesce(p_reason, '')), '')
    WHERE id = v_membership_id;
    v_action := 'updated';
  END IF;

  INSERT INTO private.go_admin_membership_audit (
    membership_id, target_user_id, actor_user_id, action,
    scope_type, country_id, region_id, city_id, permissions, reason
  )
  VALUES (
    v_membership_id, p_user_id, auth.uid(), v_action,
    p_scope_type, v_country_id, v_region_id, v_city_id, p_permissions,
    nullif(btrim(coalesce(p_reason, '')), '')
  );

  RETURN jsonb_build_object(
    'membership_id', v_membership_id,
    'user_id', p_user_id,
    'role', 'admin',
    'scope_type', p_scope_type,
    'country_id', v_country_id,
    'region_id', v_region_id,
    'city_id', v_city_id,
    'permissions', p_permissions,
    'valid_until', p_valid_until,
    'action', v_action
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.go_master_admin_assign_admin_scope(uuid, text, uuid, uuid, uuid, text[], timestamptz, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.go_master_admin_assign_admin_scope(uuid, text, uuid, uuid, uuid, text[], timestamptz, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.go_master_admin_revoke_admin_scope(
  p_membership_id uuid,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_row private.go_admin_memberships%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_master_admin() THEN
    RAISE EXCEPTION 'MASTER ADMIN required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_row
  FROM private.go_admin_memberships
  WHERE id = p_membership_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Admin membership not found';
  END IF;

  IF v_row.revoked_at IS NOT NULL OR NOT v_row.is_active THEN
    RAISE EXCEPTION 'Admin membership is already inactive';
  END IF;

  UPDATE private.go_admin_memberships
  SET is_active = false,
      revoked_by = auth.uid(),
      revoked_at = now(),
      updated_at = now(),
      reason = nullif(btrim(coalesce(p_reason, '')), '')
  WHERE id = p_membership_id;

  INSERT INTO private.go_admin_membership_audit (
    membership_id, target_user_id, actor_user_id, action,
    scope_type, country_id, region_id, city_id, permissions, reason
  )
  VALUES (
    v_row.id, v_row.user_id, auth.uid(), 'revoked',
    v_row.scope_type, v_row.country_id, v_row.region_id, v_row.city_id,
    v_row.permissions, nullif(btrim(coalesce(p_reason, '')), '')
  );

  RETURN jsonb_build_object(
    'membership_id', v_row.id,
    'user_id', v_row.user_id,
    'revoked', true,
    'revoked_at', now()
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.go_master_admin_revoke_admin_scope(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.go_master_admin_revoke_admin_scope(uuid, text) TO authenticated;
