# MOONRIDE GO — Mapbox migration status

Updated: 2026-12-04

## Working branches

- Passenger: `work/mapbox-migration-2026-12-04`
- Driver: `work/mapbox-driver-2026-12-04`
- Admin: `work/mapbox-admin-2026-12-04`

These are isolated development branches. No changes have been merged into the original app branches.

## Implemented in development branches

### Passenger
- Replaced the visible map tile source with Mapbox Dark.
- Added a Mapbox Geocoding v6 client for forward and reverse address lookup.
- Added unit tests for coordinate order, forward search, reverse lookup and missing-token behavior.
- Updated the Android workflow to accept `MAPBOX_PUBLIC_TOKEN`.
- Removed client-side TomTom references from the Passenger source.

### Driver
- Added a Mapbox raster map on the Driver home screen.
- Added an explicit user-triggered GPS locate action.
- Added a Driver build-check workflow.

### Admin
- Added a protected Admin Live Map route and screen using Mapbox raster tiles.
- Enabled the Live Map navigation entry.
- Added the Mapbox public token to the Admin build configuration.
- Added an Admin build-check workflow.

## Server routing draft — NOT DEPLOYED

A Mapbox Directions implementation has been prepared for `quote-route`, but it has **not** been deployed to Supabase. The current live `quote-route` remains unchanged.

The draft preserves the existing GO quote authorization, tariff calculation, payment flags, driver availability checks and response shape. It uses the Mapbox `driving-traffic` profile; Mapbox's current coverage documentation lists Georgia among countries with live and typical traffic ETA coverage.

## Mandatory Mapbox approval before production

MOONRIDE GO is a ride-hailing / vehicle-use application. Mapbox's Terms of Service state that vehicle-use applications require a separate development license for non-production use and a separate commercial license for production use.

There are also data-use constraints that affect the current Supabase design:

1. Mapbox Geocoding v6 does not return POIs. Search Box returns POIs, but its results are temporary and may not be stored. The current GO workflow persists selected route points in Supabase.
2. Georgia is not listed in Mapbox's country-level Geocoding/Search coverage table. Some city-level data may exist, but Batumi and Tbilisi address/POI coverage must be tested before relying on it.
2. Permanent Geocoding is the Mapbox product path for storing geocoded results; account access and permitted storage/use must be confirmed with Mapbox.
3. The current GO database stores route-leg distance, duration and geometry. Mapbox Navigation API terms restrict storing/caching API results. The prepared Directions draft must not be deployed until Mapbox confirms the proposed storage and ride-hailing use in writing, or the quote architecture is redesigned to comply.

**Do not deploy the prepared Supabase function and do not remove TomTom yet.** Keep the existing route provider active until Mapbox approval, compliant quote design and end-to-end tests are complete.

## Required configuration for testing

- GitHub Actions repository secret: `MAPBOX_PUBLIC_TOKEN`
- Supabase Edge Function secret: `MAPBOX_ACCESS_TOKEN` (only after the approved server-side usage pattern is confirmed)
- `MAPBOX_DOWNLOADS_TOKEN` is not used by the current FlutterMap/MapLibre raster-tile implementation. It is only relevant if a Mapbox SDK package requiring authenticated SDK downloads is adopted later.

Never paste token values into source control or chat. The exposed public tokens should be rotated before production use.

## Validation still required

- Confirm Mapbox token permissions and account eligibility.
- Confirm Mapbox address/POI coverage and search behavior in Batumi and Tbilisi.
- Complete Passenger Flutter analyze/tests and Android APK build.
- Complete Driver and Admin production builds.
- Implement the approved, terms-compliant route quote architecture.
- Test map rendering, address search, pickup/dropoff, up to four stops, routes, fares, GPS and Admin/Driver map behavior.
- Only after all checks pass, plan removal of TomTom secrets and code with explicit approval.
