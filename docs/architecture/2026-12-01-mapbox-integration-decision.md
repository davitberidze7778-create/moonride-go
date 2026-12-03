# MOONRIDE GO — Mapbox Integration Decision

**Date:** 2026-12-01  
**Target branch:** `work/production-readiness-2026-12-01`

## Decision

Mapbox is the selected target provider for MOONRIDE GO maps, search, routing, traffic and Driver navigation. The migration must be staged; do not switch production configuration or remove TomTom/Yandex until parity and rollback tests pass.

## SDK choices

### Maps
Use the official `mapbox_maps_flutter` package in the shared `moonride_maps` package. Keep a provider-neutral interface for map camera, markers, route geometry, pickup/drop-off pins, live driver markers, service-zone overlays and map attribution.

The current official API reference lists Maps Flutter 3.36.0 and requires Flutter 3.44.2 / Dart 3.12.0. Pin a known compatible Flutter toolchain and package version rather than relying on the unpinned CI `stable` channel.

### Driver navigation
Use Mapbox Navigation SDK v3 for Android through a native Kotlin module and Flutter platform channel. Mapbox Navigation SDK v3 is GA and includes routing, rerouting, traffic/incident avoidance, alternatives and voice instructions.

Do not make an unsupported third-party Flutter navigation package the production dependency without a separate proof-of-concept, security review and upgrade/maintenance plan. Mapbox's own mobile-app guidance says it does not provide support for Flutter/hybrid navigation integrations.

## Required credentials

- Public Mapbox access token for the Maps Flutter SDK, supplied at build/runtime via CI secrets.
- Mapbox Downloads:READ token for authenticated Maven dependency retrieval by the Android Navigation SDK.
- Never put either token in source files, logs, app UI or committed Gradle properties.

## Commercial licensing gate

Mapbox states that a Commercial Application License is required for production and non-production use of Mapbox services for vehicle usage, including ground vehicles. Because MoonrideDrive will be used by drivers in vehicles, obtain written confirmation from Mapbox and the applicable CAL/quote before production release.

Standard MAU/API usage estimates do not replace the CAL requirement. Treat this as a release blocker until confirmed in writing.

## Required map behavior

- Dark MOONRIDE Classic Blue map style with correct Mapbox attribution.
- Search suggestions and reverse geocoding in Georgian, English, Russian and Turkish.
- Fastest route, traffic-aware ETA and route geometry for fare quotes.
- Up to four intermediate stops and immutable route-leg snapshots.
- Live driver marker only for an authorized active ride.
- Service-zone boundaries and admin overlays.
- Offline/error states that never show a fake route or fake fare.
- Mapbox telemetry opt-out path as required by the SDK terms; preserve attribution controls.

## Migration sequence

1. Pin Flutter/Dart and Mapbox SDK versions; make CI deterministic.
2. Implement a provider-neutral shared map interface.
3. Use the shared Mapbox Maps SDK in Passenger, Driver, Admin and Operations Admin; do not retain alternate map-provider selectors.
4. Add Mapbox Search/Geocoding and Directions on the server side; validate Mapbox route distances/ETAs against known test routes and fare snapshots; do not call legacy providers in production.
5. Add the native Android Navigation SDK v3 bridge to Driver after the CAL and Maven credential gates are met.
6. Test Georgian/Russian/English/Turkish search, Batumi roads, route legs, traffic, GPS recovery, app backgrounding, navigation voice and rerouting on physical Android devices.
7. Cut over configuration only after the full three-app end-to-end test passes. Keep rollback to the previous provider until the observation window ends.

## Official references

- Maps Flutter v3.36.0: https://pub.dev/packages/mapbox_maps_flutter
- Maps Flutter v2.31.3 fallback: https://pub.dev/packages/mapbox_maps_flutter/versions/2.31.3
- Maps Flutter API: https://docs.mapbox.com/flutter/maps/api/latest/
- Flutter Maps install: https://docs.mapbox.com/flutter/maps/guides/install/
- Android Navigation SDK v3: https://docs.mapbox.com/android/navigation/guides/
- Navigation SDK install: https://docs.mapbox.com/android/navigation/build-with-nav-sdk/installation/
- Hybrid framework support note: https://docs.mapbox.com/help/dive-deeper/mobile-apps/
- Pricing and CAL: https://www.mapbox.com/pricing
