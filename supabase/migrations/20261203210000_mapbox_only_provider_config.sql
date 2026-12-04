-- Apply only after Mapbox quote functions have been deployed and verified.
-- Preserve the configuration rows; replace only the map-provider metadata.

do $migration$
begin
  if not exists (
    select 1 from public.go_map_provider_configs where is_active = true
  ) then
    raise exception 'No active map provider configuration exists; refusing the Mapbox cutover.';
  end if;
end;
$migration$;

update public.go_map_provider_configs
set provider_key = 'mapbox',
    public_config = coalesce(public_config, '{}'::jsonb) ||
      jsonb_build_object(
        'map_sdk', 'mapbox_maps_flutter',
        'search_provider', 'mapbox',
        'routing_provider', 'mapbox',
        'credential_storage', 'runtime_secret_not_database'
      ),
    updated_at = now();
