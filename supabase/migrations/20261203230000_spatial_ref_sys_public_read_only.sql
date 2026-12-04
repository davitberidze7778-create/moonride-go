-- PostGIS spatial reference definitions are reference data: public roles may read, but never mutate.
ALTER TABLE public.spatial_ref_sys ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS spatial_ref_sys_public_read ON public.spatial_ref_sys;
CREATE POLICY spatial_ref_sys_public_read ON public.spatial_ref_sys
  FOR SELECT TO anon, authenticated
  USING (true);
REVOKE ALL PRIVILEGES ON TABLE public.spatial_ref_sys FROM anon, authenticated;
GRANT SELECT ON TABLE public.spatial_ref_sys TO anon, authenticated;
