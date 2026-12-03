# MOONRIDE GO — Mapbox-only migration and deployment gate

**Integration branch:** `work/moonridego-bolt-mapbox-integration-2026-12-03`
**Release base:** `work/moonridego-finish-2026-12-02`

## Implemented in the working branch

- Shared Flutter Mapbox Maps SDK surface used by MoonrideGo, MDriver and MOONRIDE.
- Mobile builds require the GitHub Actions secret `MAPBOX_PUBLIC_TOKEN`; the value is never committed.
- Client map boot and server-side map adapters are separated. Supabase uses a separate server token.
- Supabase Edge Function source uses Mapbox Geocoding v6 and Directions v5 for `quote-route` and `staff-go-quote`.
- Address lookup uses Georgian primary with English, Russian and Turkish translations (`ka,en,ru,tr`).
- Edge Function CI type-checks payment, passenger route, STAFF GO route and driver registration source.
- Two-stage STAFF GO route-provider SQL migrations are staged. Final TomTom cleanup refuses to proceed if historical TomTom quote rows exist.
- Android workflows verify token configuration, run Flutter analysis/tests, build release APKs and upload named artifacts with 14-day retention.

## Live Supabase audit and changes (2026-12-03)

- Project is active and healthy.
- Live `quote-route` remains TomTom implementation (version 8).
- Live `staff-go-quote` remains TomTom implementation (version 1).
- Active `go_map_provider_configs` still points to `yandex`.
- Current counts: 5 profiles, 1 driver profile, 0 vehicles, 0 GO rides, 0 driver offers, 0 GO quotes and 0 STAFF GO quotes.
- Cash and Wallet remain enabled; TBC and BOG remain disabled; STAFF GO remains disabled.
- Applied live migration `20261203170449` (`driver_application_role_and_category_guards`). Driver/vehicle application RPCs require an active `driver` profile; vehicle submissions are limited to the six approved categories. Passenger-role and prohibited-category negative tests passed.
- Applied live migration `20261203181321` (`mapbox_only_route_provider_transitional`). The STAFF GO quote RPC now defaults to Mapbox and accepts Mapbox during the transition; TomTom remains temporarily accepted so the currently deployed function is not broken.
- Verified there are currently 0 TomTom STAFF GO quote rows and 0 total STAFF GO quote rows.
- Deployed `mapbox-provider-health` (JWT verification enabled). GitHub Actions preflight run [47172421527](https://github.com/davitberidze7778-create/moonride-go/actions/runs/47172421527) successfully reached the protected function and confirmed `serverTokenConfigured=false`, `serverTokenType=missing`, `routingDeploymentReady=false`. A mandatory gate now fails when this secret is missing: [run 47172912054](https://github.com/davitberidze7778-create/moonride-go/actions/runs/47172912054). The function never returns the token and makes no Mapbox API request.

## Required credentials and legal gate

- GitHub Actions `MAPBOX_PUBLIC_TOKEN`: configured and verified by CI. It is used only by mobile Maps SDK builds.
- Supabase Edge Function `MAPBOX_ACCESS_TOKEN`: separate server-side secret for routing and permanent geocoding. The current Supabase integration exposes no secret inventory/write action, so its presence has not yet been verified or configured through this connection. Do not paste this token into chat or commit it.
- MOONRIDE GO is a vehicle-use application. Mapbox's Terms require a separate development license for non-production vehicle-app use and a separate commercial license for production use under an active order. The current Mapbox pricing page also states that a Commercial Application License is required for vehicle-use services. Do not use live vehicle-app services until the applicable Mapbox order/licence is confirmed.
- Georgia traffic and routing coverage, Batumi address lookup, traffic accuracy, and route behaviour still need live account testing after licensing and server credentials are ready. Permanent Geocoding is used for saved ride addresses; Search Box POI results are not saved as durable favourites.

## Deployment order

1. Confirm Mapbox's applicable vehicle-use development/commercial licence and active order.
2. In Mapbox Console → Access Tokens, create a dedicated least-privilege secret token (`sk.`) for the MOONRIDE server workload. In Supabase Dashboard → Edge Functions → Secrets, add it as `MAPBOX_ACCESS_TOKEN`. Never use the mobile public `pk.` token as a substitute and never paste either token into source/chat.
3. Verify the token with the protected `mapbox-provider-health` function.
4. Deploy Mapbox versions of `quote-route` and `staff-go-quote` together.
5. Test Georgian/fallback geocoding, multi-stop Directions legs, STAFF GO single/separate modes and fare snapshots with isolated fixtures.
6. Apply `20261203200000_remove_tomtom_route_provider.sql` only after route tests pass; it aborts if historical TomTom STAFF GO quote rows exist.
7. Apply `20261203210000_mapbox_only_provider_config.sql` to switch active provider metadata from Yandex to Mapbox.
8. Remove obsolete TomTom/Yandex secrets only after confirming no deployed function/client still reads them.

**Current cutover status:** mobile app source and APK builds are ready; one safe transitional database step is live. Production server-side route functions and active provider metadata are intentionally not switched until the Supabase server token and Mapbox vehicle-use licence are verified.
