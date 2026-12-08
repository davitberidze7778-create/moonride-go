# MOONRIDE GO

MOONRIDE GO is a Flutter ride-platform project with passenger, driver and administrator experiences. The repository currently contains three primary apps and an additional scoped operations-admin client.

## Android applications

| App | Purpose | Android application ID | Build workflow |
|---|---|---|---|
| **MoonrideGo** | Passenger registration/login, Mapbox ride planning, quotes, fare selection, booking, Wallet and ride history | `ge.moonride.passenger` | `.github/workflows/passenger-android-apk.yml` |
| **MDriver** | Driver account gate, driver/vehicle application, documents, offers, ride lifecycle, GPS presence and payout requests | `ge.moonride.driver` | `.github/workflows/moonride-role-apps-apk.yml` |
| **MOONRIDE MASTER** | Master-admin management of passengers, drivers, vehicles, rides, tariffs, feature flags, vouchers, Wallet credits and driver payouts | `ge.moonride.admin` | `.github/workflows/moonride-role-apps-apk.yml` |
| **MOONRIDE Operations Admin** | Scoped city/region/country operations dashboard with read-only operational views | `ge.moonride.operationsadmin` | `.github/workflows/moonride-role-apps-apk.yml` |

The four Android targets should not be confused with the three core product roles. Operations Admin is an additional, scoped staff client; it is not a replacement for MOONRIDE MASTER.

## Source layout

- `apps/passenger` — MoonrideGo passenger application.
- `apps/driver` — MDriver driver application.
- `apps/admin` — Master Admin application.
- `apps/operations_admin` — scoped operations dashboard.
- `packages/moonride_core` — shared Classic Blue theme, brand mark, Supabase initialization, account role gate and shared safety/support components.
- `apps/shared/brand/moonride-app-icon.svg` — common M + location-pin app icon.
- `scripts/android/apply_moonride_branding.py` — applies app icons and Android labels during CI builds.

The current shared theme is a dark Classic Blue palette (deep navy surfaces, bright-blue actions, ice-white text and a yellow accent). This README does not authorize a visual redesign.

## Map provider architecture

- Mapbox is the sole target provider for the core native Passenger, Driver and Admin apps and the legacy Vue web client. The separate deployed public `moonride-app` Edge Function remains a legacy web shell with 2GIS placeholder text; see the migration status note before claiming every deployed surface is 2GIS-free.
- Flutter apps share `packages/moonride_maps` and the official `mapbox_maps_flutter` SDK.
- The Vue web client uses `mapbox-gl`; legacy Leaflet views request Mapbox dark-style tiles only.
- Supabase `quote-route` uses Mapbox Search Box/Geocoding and Directions; `staff-go-quote` uses Mapbox Directions.
- Public mobile/web token is injected as `MAPBOX_PUBLIC_TOKEN` / `VUE_APP_MAPBOX_PUBLIC_TOKEN`; Supabase routing uses a separate server-side `MAPBOX_ACCESS_TOKEN` secret.
- TomTom, Yandex and 2GIS are not permitted as runtime fallbacks. Historical route snapshots may retain provider labels for audit only.

## Existing backend and app functionality

The audited code/database contains:
- Passenger Mapbox permanent Geocoding address search and Mapbox Directions route quote flow (POI search awaits Mapbox data-storage approval), GPS, multiple stops, fare categories, booking and order history.
- Driver application and vehicle submission, secure document upload/review, offer accept/reject, ride-status changes and a GPS stream configured with Android foreground-service notification settings.
- Master Admin passenger/driver/vehicle review, ride operations, tariff editing, feature flags, voucher administration, Wallet credits and driver-payout queue handling.
- GO tariff plans, category rates, waiting rules, immutable quote snapshots and city/region/country hierarchy.
- Passenger and driver Wallet ledger tables, ride-cancellation Wallet refund logic, voucher redemption history and tenth-ride loyalty logic.
- Driver payout requests; payout completion is currently an administrator-managed process.
- Feature flags for booking, quotes, cash, Wallet, vouchers, loyalty, pricing and safety.

These are source/backend findings, not a statement that every workflow has passed a release test. The current live project contains mostly configuration and profile data; ride, offer and Wallet business rows were empty during this audit.

## Known production gaps

- TBC and Bank of Georgia card charging are disabled until official provider integration, signed webhooks, idempotency, refunds and reconciliation are implemented and tested.
- Driver sign-in currently lacks the passenger app's phone OTP and full self-registration path.
- Driver route display is now Mapbox-only; full turn-by-turn voice navigation with Mapbox Navigation SDK remains a separate integration milestone.
- Driver background GPS has foreground-notification support in source, but must pass real-device tests for screen lock, Doze, app process restart and network recovery.
- Ride ratings/reviews, general push-notification delivery, saved places and persisted language/notification preferences are not present in the audited public schema.
- Scheduled rides, Trip Share, Live Tracking, tips and add-on services have disabled feature flags and must remain unavailable until their end-to-end flows are complete.
- SOS previously opened 112 without creating an admin-visible record. The new SOS/support implementation is being developed on `work/bolt-gap-closure-2026-11-30`; its SQL is a draft and has not been applied to the live Supabase project.
- The fourth Operations Admin client is read-only. Permissioned write workflows must be designed explicitly before adding them.

## Current build/audit branch

The isolated branch `work/moonride-start-2026-12-08` tracks the Mapbox-only rollout, AI assistant integration and current Android build verification. See [the full verified feature-gap register](docs/implementation/2026-11-30-bolt-gap-register.md).

A visible screen, a database object or a successful APK build alone is not acceptance evidence. Each milestone requires:
1. code review and Flutter analysis/tests;
2. backend RLS, role/ownership and negative tests;
3. staging integration tests;
4. release APK artifacts and install/flow verification on physical Android devices.

## CI workflows

- Passenger: `.github/workflows/passenger-android-apk.yml`
- Driver, Master Admin and scoped Operations Admin: `.github/workflows/moonride-role-apps-apk.yml`

Both workflows include the current gap-closure branch. Their runs and artifacts must be checked before reporting a build as successful.
