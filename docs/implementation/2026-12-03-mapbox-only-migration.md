# MOONRIDE GO — Mapbox-only migration

**Branch:** `work/mapbox-only-migration-2026-12-03`

## Target

Mapbox is the only map, search and road-routing provider for Passenger, Driver, Admin, Operations Admin and the legacy Vue web client. TomTom, Yandex, 2GIS and OpenStreetMap are not runtime fallbacks.

## Changes made in this branch

- Added shared Flutter Mapbox map surface in `packages/moonride_maps`.
- Switched Passenger and Driver from Yandex MapKit to the shared Mapbox surface.
- Switched Admin and Operations Admin from `flutter_map` provider selection/fallbacks to the shared Mapbox surface.
- Removed Yandex Flutter dependencies, Yandex map widget, Yandex Supabase helper and Yandex Android build setup.
- Replaced Driver's Yandex Navigator deep link with an in-app Mapbox route display.
- Replaced the legacy Vue Passenger TomTom map with Mapbox GL JS, Search Box and Directions calls.
- Replaced legacy hardcoded Mapbox token in Leaflet-rendered admin/map pages with the CI-provided Mapbox public token and Mapbox dark tiles.
- Reworked Supabase source for `quote-route` and `staff-go-quote` to use Mapbox permanent Geocoding and Directions.
- Added a database migration that restricts new STAFF GO route-provider values to `mapbox` or `admin_override`, and updates the quote RPC guard/default to Mapbox.
- Added Android and Vue web build workflows that require `MAPBOX_PUBLIC_TOKEN`.

## Required credentials before release

- GitHub Actions secret `MAPBOX_PUBLIC_TOKEN`: the Mapbox public token used by Flutter and Vue clients. It needs `styles:read` and `fonts:read`; the legacy Leaflet-rendered Mapbox raster-tile views also need `styles:tiles`.
- Supabase Edge Function secret `MAPBOX_ACCESS_TOKEN`: a Mapbox read-only token stored as a Supabase secret for Directions, Search Box and Geocoding. It can be the same public `pk` token or a separate least-privilege public token; do not create or expose a broad `sk` token for read-only routing.
- Mapbox Navigation SDK `downloads:read` credential and commercial application license review if full in-app turn-by-turn voice navigation is enabled.

Never put the server-side token in a Flutter or browser build.

## Deployment sequence

1. Add and verify the GitHub public token secret and Supabase server token secret.
2. Run Flutter analyze/tests and Vue build.
3. Run the route-provider migration and deploy the Mapbox versions of `quote-route` and `staff-go-quote` together.
4. Test forward/reverse search, multi-stop routes, traffic profile, STAFF GO single/separate modes, quote snapshots and fare calculations.
5. Build and install Passenger, Driver and Admin APKs on a physical Android device.
6. Remove old TomTom/Yandex secrets only after the Mapbox functions and apps have passed verification.

## Known remaining work

- This branch is not yet deployed to the live Supabase Edge Functions.
- The Mapbox server secret and GitHub Actions secret are not set by this branch.
- Full turn-by-turn voice navigation with Mapbox Navigation SDK is not implemented; Driver currently renders the active Mapbox route in-app.
- Permanent Geocoding (`permanent=true`) is required because ride pickup/dropoff coordinates are saved; this may require an active billing method on the Mapbox account.
- Search Box POI data is temporary-only. Do not persist POI results unless Mapbox sales grants written storage rights for the ride-hailing use case.
- Vehicle-use Commercial Application License must be confirmed before production launch.
- No final APK or web release artifact is claimed until CI and device verification pass.
