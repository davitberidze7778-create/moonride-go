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

1. Add and verify the GitHub public token secret and Supabase `MAPBOX_ACCESS_TOKEN` secret.
2. Run Flutter analyze/tests and Vue build.
3. Apply `20261203190000_mapbox_only_route_provider.sql` first. It allows both providers temporarily so the live TomTom function keeps working while Mapbox is deployed.
4. Deploy the Mapbox versions of `quote-route` and `staff-go-quote` together.
5. Test permanent forward/reverse geocoding, multi-stop routes, traffic profile, STAFF GO single/separate modes, quote snapshots and fare calculations.
6. Apply `20261203200000_remove_tomtom_route_provider.sql` to remove TomTom from the database guard and constraint.
7. Build and install Passenger, Driver and Admin APKs on a physical Android device.
8. Remove old TomTom/Yandex secrets from GitHub and Supabase only after all Mapbox functions and apps have passed verification.

## Known remaining work

- This branch is not yet deployed to the live Supabase Edge Functions.
- The Mapbox server secret and GitHub Actions secret are not set by this branch.
- Full turn-by-turn voice navigation with Mapbox Navigation SDK is not implemented; Driver currently renders the active Mapbox route in-app.
- Permanent Geocoding (`permanent=true`) is required because ride pickup/dropoff coordinates are saved; this may require an active billing method on the Mapbox account.
- Search Box POI data is temporary-only. Do not persist POI results unless Mapbox sales grants written storage rights for the ride-hailing use case.
- Vehicle-use Commercial Application License must be confirmed before production launch.
- No final APK or web release artifact is claimed until CI and device verification pass.


## Deployment update — 2026-12-08

The first live backend cutover was completed on 2026-12-08:

- Supabase `quote-route` deployed as version 16 with Mapbox Search/Geocoding and Directions. The server validates passenger identity and status, validates route coordinates, stores route legs, and computes fare options from the existing GO tariff RPCs.
- Supabase `staff-go-quote` deployed as version 8 with Mapbox Directions for both single-route and separate-per-address STAFF GO modes.
- The country-level row in `go_map_provider_configs` was changed from `yandex` to `mapbox`; public configuration contains only SDK/provider/style identifiers, never credentials.
- The final `remove_tomtom_route_provider` migration was applied. The STAFF GO route-provider constraint and RPC guard now allow only `mapbox` and `admin_override`.
- The Mapbox helper now accepts `ka`, `en`, `ru`, and `tr` language codes; Passenger selects the device language and defaults to Georgian. Mapbox language coverage is uneven by language and geography, so verify Georgian, Russian and Turkish results in Batumi on-device.

The following are still release gates, not completed claims:

- Android CI must pass Flutter analysis/tests, token-presence checks and APK packaging for Passenger, Driver, Master Admin and Operations Admin.
- The GitHub Actions secret `MAPBOX_PUBLIC_TOKEN` must be present; Passenger additionally requires `GOOGLE_SERVER_CLIENT_ID`.
- Install and test all APKs on physical Android devices, including GPS, search, multi-stop routing, app backgrounding and active-ride tracking.
- Confirm Mapbox permanent Geocoding terms and the vehicle-use Commercial Application License in writing before production use.
- Do not delete legacy provider secrets until all clients, workflows and any historical/operational dependencies have passed the observation window.


## Legacy Edge Function inventory

The deployed Supabase function inventory was compared with the GitHub tree and the following missing deployed sources were copied into this branch for source control: `driver-register` v8, `mapbox-provider-health` v11 and `moonride-app` v8.

Important exception: `moonride-app` is a legacy public HTML/JavaScript shell (`verify_jwt=false`) and still contains 2GIS placeholder text and coordinate-entry booking UI. It is not the native MoonrideGo/MDriver/MOONRIDE app suite and was not silently replaced because doing so could break a separately used web client. Its code is now versioned in GitHub; a Mapbox web replacement or explicit decommission plan remains required before claiming every deployed surface is 2GIS-free.

The native passenger, driver and admin apps remain the current product targets. Do not remove the legacy function or its data until the owner confirms that no web users depend on it.
