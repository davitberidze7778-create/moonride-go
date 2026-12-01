# MOONRIDE GO — Production Readiness Audit

**Audit date:** 2026-12-01  
**Repository:** `davitberidze7778-create/moonride-go`  
**Audited source branch:** `work/bolt-gap-closure-2026-11-30`  
**Audited commit:** `d82dc9dd9fc957de216b00fb72c5b3852a237d23`  
**New work branch:** `work/production-readiness-2026-12-01`  
**Supabase project:** `ewdkhekztkzugrmsknay`

## 1. Executive conclusion

MOONRIDE GO has substantial Flutter and Supabase foundations, but it is **not production-ready** and there is not yet evidence of a complete Passenger → Driver → Admin real-ride lifecycle on physical devices.

The immediate risks are:
1. Map provider drift: Passenger/Driver source and database config say Yandex, while deployed route Edge Functions still use TomTom. The selected target is Mapbox, but a unified Mapbox implementation is not present.
2. Passenger and Driver release APK workflows currently stop because the Yandex MapKit secret is missing. The latest Passenger run passed Flutter analysis/tests but stopped before APK build.
3. The shared app theme is light, not the approved dark Classic Blue.
4. The live database has no rides, quotes, offers, vehicles, STAFF GO orders, or service-zone polygons. There is no live fleet with which to prove dispatch and tracking end-to-end.
5. The production payment integrations for TBC and Bank of Georgia are disabled and not implemented to a production acceptance standard.
6. Migration files in the audited branch do not match the live migration history by name; this must be reconciled before schema changes.
7. Security advisors report items requiring review, especially 53 authenticated-callable SECURITY DEFINER functions and three anonymous-callable PostGIS SECURITY DEFINER functions. Key inspected business functions do contain role/ownership checks, so the advisor count must not be treated as proof of an exploit; all remaining functions need review.

**No production data, schema, secrets, Edge Functions, or app source were changed during this audit.** This document was committed only to the new GitHub work branch.

## 2. Repository and application inventory

- Repository default branch: `1.0`.
- Audited branch: `work/bolt-gap-closure-2026-11-30`.
- New isolated work branch: `work/production-readiness-2026-12-01`.
- Repository tree contains 42,989 entries, including **37,698 tracked blobs under `node_modules/`** even though `.gitignore` excludes that directory.
- Root `package.json` is an old Vue 2 application named `openride.io` (Vue 2.6.11, Firebase 7.10.0). It is not the backend for the Flutter apps. Preserve it until its dependencies and any remaining production use are proven absent.
- Flutter apps:
  - `apps/passenger` — MoonrideGo.
  - `apps/driver` — MoonrideDrive.
  - `apps/admin` — Master Admin.
  - `apps/operations_admin` — additional scoped Operations Admin app.
- Shared Flutter packages:
  - `packages/moonride_core` — Supabase/auth/theme/shared components.
  - `packages/moonride_maps` — currently Yandex-only map widget.
- No Node.js service/API project, Redis, Kafka, Python AI service, AWS deployment/IaC, Docker configuration, or Flutter `pubspec.lock` files were found in the audited tree. Supabase Edge Functions are Deno TypeScript functions, not a separate Node.js backend.

## 3. Map and navigation audit

| Layer | Current observed implementation | Target gap |
|---|---|---|
| Passenger | Shared Yandex MapKit widget; Yandex place search and routing through `quote-route` | Replace with unified Mapbox provider implementation after token/licensing checks |
| Driver | Shared Yandex MapKit widget; external Yandex Navigator deep link | Embedded Mapbox navigation, voice guidance, rerouting and background lifecycle are missing |
| Master Admin | `flutter_map`; optional OSM, TomTom and Mapbox raster tiles | One consistent Mapbox-based operations map and provider configuration |
| Operations Admin | `flutter_map`; TomTom if configured, otherwise OSM | Align with the shared map/provider layer |
| Supabase map config | One active country-level row: `provider_key=yandex`; map, routing and search enabled | Must be migrated safely to the approved Mapbox target |
| Deployed `quote-route` | Active version 8; deployed source calls TomTom Orbis v3 | Deployed code differs from current branch source |
| Deployed `staff-go-quote` | Active version 1; deployed source calls TomTom Orbis v3 | Deployed code differs from current branch source |

The audited Git branch's `quote-route` and `staff-go-quote` sources import Yandex helpers, while the live deployed versions call TomTom. The database provider configuration says Yandex. This is a three-way drift and must be resolved with a staged provider adapter and parity tests, not by changing only the UI.

Mapbox is not yet integrated as the common native Maps + Search + Routing + Driver Navigation stack. The Admin tile selector is not equivalent to a complete Mapbox SDK/navigation integration. Driver navigation is currently external, not embedded.


## 3.1 Mapbox feasibility and production conditions

Official Mapbox documentation confirms that an official Flutter Maps SDK exists (`mapbox_maps_flutter`). The current official v3.36.0 release supports Android/iOS and requires Flutter 3.44.2 / Dart 3.12.0 or higher; the CI toolchain is pinned to Flutter 3.50.1. Web support is separately marked public preview. Verify the exact Dart version and package compatibility in CI before app rollout; keep v2.31.3 as a fallback if required.

Mapbox Navigation SDK v3 for Android is generally available and provides route calculation, rerouting, traffic/incident avoidance, alternative routes and voice instructions. However, Mapbox states that it does not provide support for Flutter/hybrid-framework navigation integrations. For the production Driver app, the preferred approach is the native Android Navigation SDK v3 embedded through a maintained Kotlin/Flutter platform-channel module, rather than relying on an unsupported third-party Flutter navigation package.

Android Navigation SDK installation requires authenticated access to Mapbox's Maven repository. Store the Downloads:READ secret in GitHub Actions/Gradle secrets; never commit it. The Mapbox Maps Flutter SDK also requires a public access token at app build/runtime.

**Licensing blocker:** Mapbox's pricing/licensing page says a Commercial Application License (CAL) is required for production and non-production use of Mapbox services for vehicle usage, including ground vehicles. MOONRIDE's Driver navigation is intended for use in vehicles. Obtain written Mapbox confirmation and the applicable CAL/quote before production deployment. Do not assume ordinary mobile MAU/API pricing alone covers vehicle use.

Mapbox attribution/wordmark must remain visible where required. If the attribution control is hidden, the app must provide the required telemetry opt-out path. Design the map controls so attribution and user privacy controls remain compliant.

Implementation decision:
1. Add the official Mapbox Flutter Maps SDK to the shared map package only after pinning a compatible Flutter/Dart toolchain.
2. Add a provider interface so Passenger, Driver, Admin and Operations Admin do not each implement provider-specific map logic independently.
3. Implement Maps/Search/Geocoding/Routes with Mapbox and compare results against the current TomTom/Yandex behavior in shadow tests.
4. Integrate Navigation SDK v3 natively for Driver after the Maven credential and CAL prerequisites are met.
5. Keep the existing provider and production Edge Functions available until route, fare, dispatch and device parity tests pass.

Official references:
- Mapbox Maps SDK for Flutter: https://docs.mapbox.com/flutter/maps/api/latest/
- Flutter Maps installation: https://docs.mapbox.com/flutter/maps/guides/install/
- Mapbox Android Navigation SDK v3: https://docs.mapbox.com/android/navigation/guides/
- Android Navigation SDK installation: https://docs.mapbox.com/android/navigation/build-with-nav-sdk/installation/
- Mapbox mobile/hybrid framework support note: https://docs.mapbox.com/help/dive-deeper/mobile-apps/
- Mapbox pricing and Commercial Application License: https://www.mapbox.com/pricing

## 4. Flutter app audit

### Passenger
- Large single entry file: `apps/passenger/lib/main.dart` (about 3,176 lines).
- Source includes phone OTP, Google sign-in, password recovery, GPS, pickup/destination selection, stops, quotes, fare selection, cash/wallet UI and ride history.
- Three main bottom-navigation destinations exist: Home, Orders, Profile.
- Uses Yandex in the audited branch.
- Existing tests are mostly UI/smoke checks; they do not prove real SMS, Google OAuth, route-provider, payment, dispatch, or full ride lifecycle.
- Current CI run `46638553310`: Flutter analysis and Passenger tests passed; release build was skipped because the Yandex MapKit key check failed. No Passenger APK artifact was produced in that run.

### Driver
- Large single entry file: `apps/driver/lib/main.dart` (about 1,038 lines).
- Source includes driver application/profile, vehicle flow, GPS presence, offer accept/reject and ride-status transitions.
- Uses Yandex MapKit and launches external Yandex Navigator.
- In-app navigation, complete background GPS reliability, reconnect, Doze and process-restart behavior remain unverified.
- Existing automated test is a smoke test, not a real ride/driver lifecycle test.
- Latest relevant CI run `46639236063`: Driver analysis/tests passed; release build was skipped because the Yandex MapKit key check failed.

### Master Admin and Operations Admin
- `apps/admin` contains Master Admin functions: dashboard, passenger/driver/vehicle views, ride operations, feature switches, tariff visibility and scoped-admin management.
- `apps/operations_admin` is a separate scoped-admin app. The repository therefore contains four Flutter clients, not only three.
- Admin uses `flutter_map`, not the shared Yandex package. Its map provider selection is local UI configuration.
- Automated tests are smoke-level. Cross-city denial, financial operations, admin write authorization and complete operational workflows need integration/negative tests.
- The workflow matrix maps `apps/admin` to the MOONRIDE MASTER APK and `apps/operations_admin` to the MOONRIDE ADMIN APK. In run `46639236063`, the Master Admin job failed during SVG-renderer installation; the scoped Operations Admin job completed its APK build successfully.

### Design
- `moonride_core` currently sets `Brightness.light`; the Passenger test explicitly expects the light palette and `#F1F6FD` background.
- This does not match the approved dark Classic Blue design.
- Rework must preserve the MOONRIDE M + yellow location-pin identity, multilingual ka/en/ru/tr support and the agreed user journeys.

## 5. Live Supabase audit

Project status: `ACTIVE_HEALTHY`; PostgreSQL 17.11, region `eu-central-1`.

Observed table inventory:
- 64 public base tables.
- 3 private-schema tables.
- 2 cron-schema tables.

Current live row counts:
| Table | Rows |
|---|---:|
| profiles | 5 |
| driver_profiles | 1 |
| vehicles | 0 |
| go_rides | 0 |
| go_driver_offers | 0 |
| ride_quotes | 0 |
| staff_go_orders | 0 |
| go_service_zones | 0 |

Profile roles: 1 driver, 1 master_admin, 3 passengers. There is no approved vehicle or ride data to prove the real dispatch and tracking workflow.

International/location data currently contains one enabled country (Georgia), one region (Adjara), and one enabled city (Batumi), with `Asia/Tbilisi`. The international hierarchy exists, but no service-zone polygons are present. GPS-to-service-zone resolution therefore cannot be accepted as production-ready.

### Tariffs
- One active plan: `BATUMI_TAXI_2026_V1`, city scope, GEL.
- Minimum fare 1.20 GEL; included distance 1.300 km; included movement time 4 minutes; extra movement minute rate 0.0800; free waiting 3 minutes.
- Six categories are active: ECONOM_GO 1.20, ECONOM_PLUS_GO 1.25, COMFORT_GO 1.35, COMFORT_PLUS_GO 1.60, XL_GO 1.71, PREMIUM_GO 2.00 GEL/km.
- `GROUP_RIDE_GO` and `MINIVAN_GO` remain in the rate table but their vehicle categories are inactive. Keep historical rows; verify that all client and quote paths filter inactive categories.

### Feature flags
- Enabled: ride booking/dispatch, cash, wallet, live ride quote, multiple stops, loyalty 10th ride, driver payouts, SOS and several pricing controls.
- Disabled: TBC, Bank of Georgia, live tracking, STAFF GO, scheduled rides, and several add-ons.
- Duplicate/inconsistent keys exist: `loyalty.10ride25=false` vs `loyalty.10th_ride=true`; `promo.vouchers=false` vs `promos.vouchers=true`. Confirm canonical keys before enabling features.
- Private Storage buckets exist for driver documents and vehicle photos, each with a 10 MB limit and restricted MIME types.

### Edge Functions
Four active functions:
- `quote-route` v8 (JWT verification enabled).
- `moonride-app` v2 (JWT verification disabled; serves a legacy web app surface and must remain under separate review).
- `staff-go-quote` v1 (JWT verification enabled).
- `staff-go-dispatch` v1 (JWT verification enabled).

The deployed route functions use TomTom even though branch source and database provider configuration currently say Yandex.

## 6. Migration history drift

- Audited branch contains 30 migration SQL files.
- Live Supabase migration history contains 43 rows.
- Name-level comparison finds two branch migration names not present in live history: `go_protect_route_points_after_legs` and `go_validate_route_leg_adjacency`.
- Sixteen live migration names have no same-named file in this branch; some may have equivalent/renamed SQL or effects already represented in the schema.
- The branch contains two files with the same migration name `scoped_admin_city_selector_rpc` under different timestamps.

**Do not apply or reset migrations until every difference is reconciled against live schema/function definitions and the existing migration history.** No migration was applied during this audit.

## 7. Security and performance findings

Supabase security advisors reported:
- 3 private tables with RLS enabled and no policies. This may be intentional for private-schema isolation; verify intended access paths.
- 1 public table without RLS: `public.spatial_ref_sys` (PostGIS metadata).
- PostGIS extension installed in `public`.
- 3 anonymous-callable SECURITY DEFINER PostGIS functions (`st_estimatedextent` overloads).
- 53 SECURITY DEFINER functions callable by authenticated users.
- Auth leaked-password protection is not enabled.

The 12 initially inspected business functions include explicit authorization checks for Master Admin actions, passenger quote ownership, active driver status, driver vehicle approval and ride-state ownership. A follow-up catalog scan found 79 SECURITY DEFINER functions in total, 53 executable by authenticated users and three PostGIS `st_estimatedextent` overloads executable by anon. The 50 application-owned exposed functions showed direct auth/role/ownership checks or delegated scoped-admin checks; the scoped admin endpoints call `private.go_admin_has_permission`, which checks `auth.uid()`, admin role, city scope and the requested permission. This is a positive preliminary finding, not a substitute for negative tests and complete manual review. Do not mass-revoke function permissions based only on advisor counts. Review every SECURITY DEFINER function, its search_path, execute grants, role/ownership validation and negative tests before production.

Performance advisors reported 13 unindexed foreign keys, 101 unused indexes and 15 tables with multiple permissive policies. Treat unused-index findings cautiously because the project currently has almost no ride traffic; optimize after query plans and load tests.

## 8. CI/build evidence

- Latest Passenger workflow run `46638553310`: Flutter analysis passed, tests passed, Yandex MapKit secret check failed, APK build skipped, no artifact.
- Latest Driver/Admin workflow run `46639236063`: Driver analysis/tests passed but Yandex MapKit secret check failed and APK build skipped. The workflow matrix maps `apps/admin` to MOONRIDE MASTER, which failed at SVG-renderer installation; `apps/operations_admin` maps to MOONRIDE ADMIN and its APK build succeeded.
- Build success is not proof of installation, login, GPS, dispatch, payment or real-device operation.
- Android project files are generated during CI; native Android configuration and SDK setup need reproducibility checks.
- No Flutter lockfiles were found in the audited tree.
- On the new work branch, the shared theme was changed to dark Classic Blue and Passenger palette literals/tests were updated. Both Android workflows were pinned to Ubuntu 24.04 and Flutter 3.50.1; the SVG renderer install now refreshes apt metadata. These commits are not yet validated by a fresh CI run because the GitHub connector did not start Actions after committing.

## 9. Production gaps to close

1. Unified Mapbox provider abstraction for all clients and server-side route/search functions; verify commercial licensing for embedded driver navigation and obtain required credentials.
2. Dark Classic Blue theme and consistent branding across all apps.
3. Production auth: real SMS provider, Android Google OAuth configuration, recovery links, rate limits, MFA for privileged admins and real-device verification.
4. Fleet onboarding: real driver identity/document upload, approved vehicle, category assignment, city assignment and fresh GPS.
5. Real dispatch, offers, acceptance race handling, lifecycle, tracking, cancellation and reconnect tests.
6. Embedded driver navigation with voice guidance, rerouting and background behavior.
7. Production payment integrations for TBC/BOG, secure webhooks, idempotency, refunds, reconciliation and ledger verification. Do not enable card flags before provider acceptance tests.
8. Wallet, vouchers, loyalty, payouts and STAFF GO full scenario tests; canonical feature-flag names.
9. SOS incident records, push notification delivery, support tickets, ratings, trip sharing, pickup PIN and contact safety.
10. Service-zone geometry and international currency/timezone/provider/tariff test data.
11. Migration-history reconciliation and full RLS/SECURITY DEFINER review.
12. Repository cleanup: isolate legacy Vue/OpenRide app and tracked `node_modules` safely after dependency audit; do not delete history or legacy assets before replacement is verified.
13. Add reproducible lockfiles, integration tests, staging environment, observability, backup/restore and release gates.

## 10. Recommended implementation sequence

**Phase 0 — Audit and safety baseline (this phase):** inventory, live schema/Edge Function comparison, migration reconciliation, security review, CI evidence and acceptance matrix.

**Phase 1 — Release foundation:** establish isolated staging configuration, pin Flutter dependencies/lockfiles, fix deterministic Android build workflows, add integration-test scaffolding, establish backup/restore and observability.

**Phase 2 — Mapbox migration:** create provider interfaces; implement and test Passenger, Driver, Admin and Operations Admin maps/search/routing; add embedded Driver navigation only after licensing/SDK feasibility is confirmed. Run old and new route providers in shadow comparison before cutover.

**Phase 3 — Product flows:** complete Passenger booking, Driver online/offer/trip lifecycle, Master Admin operations, scoped Operations Admin and STAFF GO.

**Phase 4 — Production services:** Node.js/TypeScript API as a modular service where it adds value; keep PostgreSQL authoritative; add Redis for ephemeral presence/cache only; Python for analytics/AI; AWS deployment for services that need it. Keep Kafka as a later scale step, not a day-one dependency. MySQL is not required while PostgreSQL is the existing system of record.

**Phase 5 — Payments, security and internationalization:** payment-provider certification, ledger and reconciliation; role/negative tests; service-zone geometry; country/currency/timezone/provider/tariff tests.

**Phase 6 — Release acceptance:** staging and physical-device end-to-end tests across all three product apps; crash/network/background testing; load/security/backup restore tests; release APKs and rollout/rollback plan.

## 11. Change-control rules

- All code changes for this effort go to `work/production-readiness-2026-12-01`; do not commit directly to `1.0`.
- Keep current production Supabase data and existing functions until a replacement passes tests.
- No destructive SQL, migration reset, secret replacement, production Edge Function deployment, billing activation or external account change without a separate explicit confirmation of the exact operation.
- Use additive/expand-contract migrations, backups, dual-run verification and rollback plans.
- Report test evidence and known limitations; never label an app production-ready based on a screen or APK alone.
