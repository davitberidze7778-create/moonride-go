# MOONRIDE GO — Mapbox-only migration and deployment gate

**Integration branch:** `work/moonridego-bolt-mapbox-integration-2026-12-03`
**Release base:** `work/moonridego-finish-2026-12-02`

## Implemented in this working branch

- Shared Flutter Mapbox Maps SDK surface used by MoonrideGo, MDriver and MOONRIDE.
- Client builds require the GitHub Actions secret `MAPBOX_PUBLIC_TOKEN`; workflows fail if it is missing.
- Supabase Edge Function source uses Mapbox Geocoding v6 and Directions v5 for `quote-route` and `staff-go-quote`.
- Edge Function type-check workflow includes payment, passenger routing and STAFF GO routing code.
- Two-stage STAFF GO route-provider SQL migration is retained. The final stage aborts if historical TomTom quote rows exist.
- A separate provider-config migration is staged so the live Yandex config is not switched before the Mapbox server functions are ready.

## Live Supabase audit

- Project health: active and healthy.
- Live `quote-route` still runs its TomTom implementation.
- Live `staff-go-quote` still runs its TomTom implementation.
- Active `go_map_provider_configs` row is still `yandex`.
- Live counts at audit time: 5 profiles, 0 vehicles, 0 GO rides, 0 driver offers, 0 GO ride quotes and 0 STAFF GO quotes.
- No production data was deleted or changed during the integration.

## Required credentials

- GitHub Actions secret `MAPBOX_PUBLIC_TOKEN`: public client token for Flutter Maps SDK.
- Supabase Edge Function secret `MAPBOX_ACCESS_TOKEN`: server-side least-privilege token for Directions and permanent Geocoding. This is a separate setting.
- Never put a broad secret token into an APK or browser bundle.

## Legal and coverage gate

MOONRIDE GO is a vehicle-use application. Mapbox Terms require a separate development license for non-production use and a separate commercial license for production use under an active order. Live Mapbox use must remain disabled until the required license is confirmed.

Georgia/Batumi road routing, traffic fallback behavior, address search language coverage, geocoding retention rights and POI data-storage rules must be validated before release. Directions `driving-traffic` falls back to standard driving where traffic coverage is unavailable.

## Deployment order

1. Obtain Mapbox's required vehicle-use development/commercial licensing confirmation.
2. Set and verify the Supabase Edge Function secret `MAPBOX_ACCESS_TOKEN`.
3. Deploy Mapbox versions of `quote-route` and `staff-go-quote` together.
4. Apply `20261203190000_mapbox_only_route_provider.sql` (transitional database guard).
5. Test forward/reverse geocoding, multi-stop routes, route legs, STAFF GO single/separate modes and fare snapshots using isolated fixtures.
6. Apply `20261203200000_remove_tomtom_route_provider.sql` (final database guard; it aborts if historical TomTom STAFF GO quote rows remain).
7. Apply `20261203210000_mapbox_only_provider_config.sql` to switch the active provider metadata from Yandex to Mapbox.
8. Remove obsolete TomTom/Yandex secrets only after successful operation and confirmation no deployed function or client still reads them.

The connected Supabase toolset does not provide an Edge Function secrets-write operation. Therefore live Edge Functions and database provider configuration are intentionally not deployed or switched by this integration.
