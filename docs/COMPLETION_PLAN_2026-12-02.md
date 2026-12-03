# MOONRIDE GO completion plan

**Working branch:** `work/moonridego-finish-2026-12-02`  
**Base:** `work/centralized-payments-2026-12-01`  
**Mapbox decision (updated 2026-12-03):** Mapbox is the selected primary map SDK for Passenger, Driver, and Admin. A shared Mapbox renderer is in the work branch. However, MOONRIDE GO is a vehicle-use application: Mapbox's published Terms of Service require a separate development license for non-production vehicle-app use and a separate commercial license for production use. Do not enable live Mapbox services or distribute a production Mapbox build until those licenses and the current Product Terms are confirmed in an active order. A free account/public token alone is not sufficient.

## Product decisions

- Passenger, Driver, and Admin are separate apps sharing one Supabase backend.
- Continue completing all app screens, business logic, authentication, dispatch, staff rides, admin operations, payment simulation, wallet rules, notifications, and test coverage alongside the shared Mapbox integration.
- Mapbox is the selected primary map renderer across all three apps. The shared Mapbox SDK is compiled with a build-time public token; until the user provisions that token, runtime map tiles remain intentionally unavailable. Never hardcode tokens or pretend map tiles/routes are live.
- Keep map provider behind an interface so adding Mapbox does not rewrite ride, quote, dispatch, or UI business logic.
- Public trial for 30 days; all trial payments are simulated. Keep Cash, TBC, Bank of Georgia, and MOONRIDE Wallet business methods represented, but do not process live money in trial.
- Preserve existing tariffs, wallet rules, voucher/loyalty rules, and user data.
- No destructive cleanup, data reset, production deploy, secret rotation, or main-branch merge without a separately reviewed rollout and explicit approval.

## Verified baseline (2026-12-02)

- Supabase project `ewdkhekztkzugrmsknay` is `ACTIVE_HEALTHY`, PostgreSQL 17.11.
- Active Edge Functions: `quote-route` v8, `moonride-app` v2 (JWT verification off), `staff-go-quote` v1, `staff-go-dispatch` v1.
- The app branch is being migrated from Yandex/legacy raster tiles to one shared native Mapbox Flutter SDK renderer in Passenger, Driver, and Admin.
- Mapbox account/token is not yet available; code and CI support build-time token injection, but live map rendering cannot be verified until the token is supplied.
- Production DB has one active Batumi GEL tariff plan, 30 feature flags, zero vehicles, zero GO rides, zero driver offers, zero wallet accounts and zero payment attempts.
- Supabase reports RLS disabled on `public.spatial_ref_sys` (critical). Do not blindly enable RLS: verify PostGIS access requirements and policy implications first.
- Existing international geo migrations are already in live migration history; do not replay them.
- Payment PR #7 is draft and not deployed. Live bank checkout must remain disabled during the Public simulated-payment trial.

## Delivery order — nine roadmap stages

1. **Baseline:** reconcile app roots, branches, workflows, production migrations, package versions, and Android runtime requirements.
2. **Backend audit:** review RLS/policies, SECURITY DEFINER grants, triggers, quote snapshots, tariff overlap constraints, route-leg sequencing, feature-flag naming, Storage, Auth, dispatch, and payment contracts.
3. **Safe backend corrections:** prepare additive, reversible SQL migrations and negative tests in version control; apply only after review and isolated validation. Preserve all data.
4. **Admin APK:** finish Master Admin vs Operations Admin authorization, dashboard, passenger/driver/vehicle/document review, tariffs, feature flags, finance, reports, support, and operational actions.
5. **Dispatch / Shared Ride:** verify offer lifecycle and expiry, safe retry/expansion, approved vehicle matching, STAFF GO addresses and passenger roster, separate/combined dispatch and reporting.
6. **Driver APK:** complete onboarding, document/vehicle workflow, online presence, GPS permissions/background updates, offer acceptance/rejection, active trip lifecycle, navigation contract, earnings and payout views.
7. **Passenger completion:** complete phone OTP, Google native sign-in, password recovery, Bolt-like home, address autocomplete contract, route stops, fare/quote expiry, booking/cancellation, order history, profile, SOS and safety.
8. **Payments / Wallet:** finish simulated trial payments end-to-end, wallet ledger/top-up/refund/withdrawal rules, voucher and loyalty application, admin financial controls, and idempotent payment state transitions. Keep real bank processing disabled until credentials, agreements and sandbox verification exist.
9. **Geography / final testing / launch:** verify GPS-derived country/city, currency, timezone, service coverage, provider-independent route/quote contracts, Android installs and end-to-end tests. Verify Mapbox credentials, attribution/telemetry requirements, routing/search/geocoding and navigation before launch.

## Shared Mapbox architecture

- Separate UI, view-model/state, repositories, and external services.
- Stable domain models for coordinates, places, route legs, ETA, distance, fare quote, trip, driver offer, and service area. Domain models must not import a map SDK.
- Define a map-provider interface for map display, camera, markers, route rendering, and map taps; isolate it from ride/dispatch/quote repositories.
- Define location service separately from map rendering. GPS permission, current coordinates, background updates and geocoding contracts must be testable without a map SDK.
- Define routing/quote separately from map rendering. Until final provider integration, use backend quote results or deterministic fakes in tests; do not fabricate live road routes.
- Use repository abstractions and injectable fakes for auth, rides, dispatch, payments, wallet, staff rides and location. Follow Flutter's separation-of-concerns and testability guidance.

## Validation gates

- Unit tests for domain rules, tariff calculations, offer expiry, payment simulation, wallet ledger, voucher/loyalty, and authorization.
- Widget tests for Passenger, Driver and Admin primary flows.
- Integration tests against isolated fixtures; no destructive production tests.
- Three APKs built from the same commit, with artifact IDs recorded.
- Runtime evidence must separately record installation, launch, authentication, GPS permission, backend connectivity and end-to-end ride flow. Build success alone is not runtime proof.
- Driver dispatch testing requires a valid approved test vehicle in a controlled environment.
- Do not add build-monitor automation; a separate monitor already exists.

## Immediate blockers

- Mapbox vehicle-app development and commercial licenses have not been obtained. Contact Mapbox sales for a written order/confirmation before using the SDK in this ride-hailing app.
- Public map token is not available, so no live map runtime test is possible.
- Search/POI, geocoding, directions data-retention and Georgia traffic coverage need account-level testing and license review before wiring them into the persistent ride quote schema. Search Box results are temporary-use only; do not persist them as a MOONRIDE location database.
- Driver cannot pass live dispatch testing until a valid approved test vehicle exists in an isolated environment.
- Security findings, especially PostGIS system table access, require reviewed policies rather than blind changes.
- Payment PR #7 must be reconciled with simulated-only trial requirements before deployment.
