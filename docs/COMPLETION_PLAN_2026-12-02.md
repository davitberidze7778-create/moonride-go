# MOONRIDE GO completion plan

**Working branch:** `work/moonridego-finish-2026-12-02`  
**Base:** `work/centralized-payments-2026-12-01` at `def6f3e72896179280fce6bd1d5befcaa6e2c10b`  
**Production safety:** Do not merge to `1.0`, apply production migrations, deploy Edge Functions, rotate secrets, or delete legacy resources as part of this branch without a separately reviewed rollout and explicit approval.

## Product decisions carried forward

- Passenger, Driver, and Admin are separate apps on one shared Supabase backend.
- Mapbox is the primary embedded map/navigation provider across all three apps.
- Keep a provider-agnostic adapter boundary; do not remove existing provider code until Mapbox has passed app and geography tests and a separate removal approval is obtained.
- Trial is Public for 30 days. Trial payment handling is simulated; retain the agreed Cash, TBC, Bank of Georgia, and MOONRIDE Wallet business methods without processing live money in trial.
- Preserve the existing tariff data, wallet rules, voucher/loyalty rules, and user data.
- No destructive cleanup, data reset, production deploy, or main-branch merge in this work branch.

## Verified baseline (2026-12-02)

- Supabase project `ewdkhekztkzugrmsknay` is `ACTIVE_HEALTHY`, PostgreSQL 17.11.
- Active Edge Functions: `quote-route` v8, `moonride-app` v2 (JWT verification off), `staff-go-quote` v1, `staff-go-dispatch` v1.
- The live provider config selects Yandex at country scope. The current shared Flutter map package depends on `yandex_maps_mapkit`; Passenger and Driver import the Yandex widget. This conflicts with the approved Mapbox primary decision.
- The production DB has one active Batumi GEL tariff plan, 30 feature flags, zero vehicles, zero GO rides, zero driver offers, zero wallet accounts and zero payment attempts.
- Supabase reports RLS disabled on `public.spatial_ref_sys` (critical). Do not blindly enable RLS: first verify PostGIS access requirements and policy implications.
- Existing international geo migrations are already present in live migration history; do not replay or recreate them.
- Payment PR #7 is draft and has not been deployed to production. Its current scope describes live bank checkout code, which must remain disabled in the Public simulated-payment trial.

## Completion gates (nine roadmap stages)

1. **Baseline:** reconcile all app roots, branches, workflow definitions, current production migrations and runtime requirements.
2. **Backend audit:** review RLS/policies, SECURITY DEFINER grants, triggers, quote snapshots, tariff overlap constraints, route-leg sequencing, feature-flag naming, Storage and auth.
3. **Safe backend corrections:** prepare additive, reversible SQL changes and negative tests in version control; apply only after review and isolated validation.
4. **Admin APK:** finish Master Admin vs Operations Admin boundaries, finance/driver/document/tariff screens and build artifacts.
5. **Dispatch / Shared Ride:** verify offer lifecycle, expiry, expansion worker, approved vehicle matching, STAFF GO addresses and separate/combined dispatch.
6. **Driver APK:** Mapbox map/navigation, onboarding/document review flow, approved vehicle, background location, offers, active trip, wallet/payout.
7. **Passenger completion:** phone OTP, Google native sign-in, recovery, Bolt-like home, address autocomplete, route/stops/quote expiry, ride lifecycle and safety.
8. **Payments / Wallet:** implement simulated trial flows end-to-end first; preserve bank/wallet integration behind disabled production gates until credentials, contracts and sandbox tests are available.
9. **Geography / final test / launch:** GPS country/city resolver, country currency/timezone/provider/service zones, Georgian coverage tests, Android install/runtime tests, security regression and staged rollout.

## Current blockers and evidence requirements

- Current shared maps package is Yandex-only, not provider-agnostic. Mapbox Flutter SDK must be pinned to a version compatible with the repository's Flutter/Dart toolchain; verify package requirements before editing.
- Mapbox public token must be provided through GitHub Actions secret / dart-define, never hardcoded. If absent, CI must fail clearly rather than silently ship a blank map.
- Mapbox attribution and telemetry opt-out requirements must be respected.
- Driver cannot pass live dispatch testing until at least one valid approved vehicle exists in a controlled test environment.
- Build success is not runtime proof. Record APK artifact IDs, install evidence, app launch, map load, auth and end-to-end ride tests separately.
- Never use production customer data for destructive test scenarios; use isolated test accounts/fixtures.

## Next implementation order

1. Mapbox migration design and package/toolchain compatibility check.
2. Add a shared provider interface and Mapbox implementation without deleting the Yandex adapter yet.
3. Add Mapbox CI secret checks and build the three apps on one commit.
4. Add automated tests for map provider selection, quote/payment simulation, feature flags and auth.
5. Prepare a reviewed Supabase correction migration; do not apply it to production in this branch.
