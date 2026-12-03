# MOONRIDE GO — Mapbox-only migration and deployment gate

**Integration branch:** `work/moonridego-bolt-mapbox-integration-2026-12-03`
**Release base:** `work/moonridego-finish-2026-12-02`

## Implemented in the working branch

- Shared Flutter Mapbox Maps SDK surface used by MoonrideGo, MDriver and MOONRIDE.
- Mobile builds require the GitHub Actions secret `MAPBOX_PUBLIC_TOKEN`; the value is never committed.
- Client map boot and the server-side map adapters are separated. Supabase uses a separate server token.
- Supabase Edge Function source uses Mapbox Geocoding v6 and Directions v5 for `quote-route` and `staff-go-quote`.
- Address lookup defaults to Georgian primary with English, Russian and Turkish translations (`ka,en,ru,tr`).
- Edge Function CI type-checks payment, passenger route, STAFF GO route and driver registration source.
- Two-stage STAFF GO route-provider SQL migrations are staged. Final TomTom cleanup refuses to proceed if historical TomTom quote rows exist.
- Provider config migration is staged separately so the active Yandex config is not switched before server functions are ready.

## Live Supabase audit (2026-12-03)

- Project is active and healthy.
- `driver-register` is deployed at version 2 with JWT verification enabled.
- Live `quote-route` still runs its TomTom implementation.
- Live `staff-go-quote` still runs its TomTom implementation.
- Active `go_map_provider_configs` remains `yandex`.
- Current counts: 5 profiles, 1 driver profile, 0 vehicles, 0 GO rides, 0 driver offers, 0 GO quotes and 0 STAFF GO quotes.
- Cash and Wallet remain enabled; TBC and BOG remain disabled; STAFF GO remains disabled.
- Applied live migration `driver_application_role_and_category_guards` (version `20261203170449`). Driver and vehicle application RPCs now require an active `driver` profile; vehicle submissions are limited to the six approved categories.
- Negative tests passed for passenger-role application submission and for the prohibited `GROUP_RIDE_GO` / `MINIVAN_GO` categories.
- No business rows were created, deleted or modified by these negative tests.

## Required credentials

- GitHub Actions secret `MAPBOX_PUBLIC_TOKEN`: public client token for Flutter Maps SDK. The mobile CI guard confirms it is configured; the token value is hidden.
- Supabase Edge Function secret `MAPBOX_ACCESS_TOKEN`: server-side least-privilege token for Directions and permanent Geocoding. It is a separate setting. The current Supabase integration does not expose a secret-write action, so this server secret has not been set or verified.
- Never put a broad/secret token in an APK or browser bundle.

## Legal and coverage gate

MOONRIDE GO is a vehicle-use application. Mapbox's Terms require a separate development license for non-production use and a separate commercial license for production use under an active order. Live Mapbox vehicle-app usage must remain disabled until the required license is confirmed.

Mapbox's current traffic coverage list includes Georgia, but real route accuracy, local traffic behavior, address-search coverage and user experience still require live account testing in Batumi. Geocoding v6 supports permanent address results when the request uses `permanent=true`; it does not provide a full POI catalogue. Search Box POI responses are temporary-use only and must not be saved as user favourites or durable place records without the corresponding licence/retention permission.

## Deployment order

1. Obtain Mapbox's required vehicle-use development/commercial licensing confirmation.
2. Set and verify Supabase Edge Function secret `MAPBOX_ACCESS_TOKEN` using the Supabase project dashboard.
3. Deploy Mapbox versions of `quote-route` and `staff-go-quote` together.
4. Apply `20261203190000_mapbox_only_route_provider.sql` (transitional database guard).
5. Test forward/reverse geocoding, Georgian and fallback language results, multi-stop route legs, STAFF GO single/separate modes and fare snapshots with isolated fixtures.
6. Apply `20261203200000_remove_tomtom_route_provider.sql` (final database guard; it aborts if historical TomTom STAFF GO quote rows remain).
7. Apply `20261203210000_mapbox_only_provider_config.sql` to switch active provider metadata from Yandex to Mapbox.
8. Remove obsolete TomTom/Yandex secrets only after successful operation and confirmation no deployed function or client still reads them.

The live Edge Functions and provider config have intentionally not been switched. Missing server token or licensing would make live quote/routing calls fail or create unlicensed Mapbox usage.
