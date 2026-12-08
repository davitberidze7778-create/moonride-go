# MOONRIDE — Bolt-class product rebuild

Date: 2026-12-08
Status: active rebuild specification

## Product rule

Build a complete ride-hailing product with the familiar interaction patterns and service capabilities expected from a modern ride-hailing app. MOONRIDE is the only product identity. Preserve the existing MOONRIDE fare categories and fare values. Do not add unrelated product concepts, memberships, social features, advertising, or experimental ride types.

This is an independent implementation: do not copy Bolt source code, logos, illustrations, exact screen artwork, or proprietary assets. Recreate the expected product capability with MOONRIDE branding and original UI. Do not surface unrelated add-on products such as STAFF GO, MOONRIDE FOOD, family/business profiles, or other experimental modules in the core passenger, driver, or admin navigation. Keep their existing data/code intact unless separately approved.

## What remains unchanged

- Product name: MOONRIDE (passenger app label: MOONRIDE; driver app label: MOONRIDE Driver).
- Existing active fare catalogue, category codes, fare calculation rules, waiting rules, currency and city configuration.
- Existing Supabase identities, user profiles, ride records, payment records, driver records, and operational data.
- Existing Mapbox provider direction.
- Existing backend quote, dispatch, ride lifecycle and payment authority. Client screens must not invent prices or mark a payment successful locally.

## Product surfaces

### Passenger
- Phone/email authentication and supported Google sign-in, password recovery and profile.
- Map-first home with current pickup, destination search, recent/saved places where supported, map pin selection and route preview.
- Server-quoted distance, ETA and final fare estimate.
- Vehicle/fare category selection using only the existing tariff catalogue.
- Payment method selection from currently configured methods.
- Request, matching, driver assigned, driver approaching, arrived, in-trip and completed states.
- Live driver/vehicle details, call/chat contact where backend capabilities exist, share-trip and SOS during an active trip.
- Ride history, receipt, cancellation policy and rating.
- Bottom navigation limited to Home, Activity and Profile.

### Driver
- Secure sign-in and driver approval/onboarding.
- Online/offline availability with permission-aware background location.
- Incoming ride offer with pickup/dropoff, distance, ETA, fare and accept/decline countdown.
- Navigation handoff or in-app Mapbox navigation according to implemented provider capability.
- Ride state controls: accepted, arriving, arrived, start, complete, cancel with reason.
- Passenger contact and safety tools during an active trip.
- Earnings, completed trips, payout/payment status and vehicle/documents profile.

### Admin
- Master-admin access with MFA and role/permission checks.
- Operational overview: active rides, online drivers, new users, pending driver/vehicle reviews.
- Searchable passenger and driver records with status and ride history.
- Driver/vehicle/document approval and suspension workflow.
- Live ride monitoring, support interventions, cancellation and incident handling with audit trail.
- Fare catalogue management with validation and change history; do not silently change existing prices.
- Payment/payout reconciliation and controlled voucher/refund actions only where supported by backend.
- City/service configuration, role management, feature flags, audit logs and incident/backup status.

## Design direction

- Consistent light, high-contrast mobility UI with graphite text, white surfaces, generous spacing, rounded cards and a restrained green action color.
- Map remains the dominant surface on passenger home.
- One primary action per screen; clear loading, empty, offline, permission-denied and recoverable-error states.
- Driver UI prioritizes large touch targets, readable trip state and minimal distraction.
- Admin UI prioritizes information density, filters, tables/cards, confirmation for destructive actions and auditability.
- Georgian, English, Russian and Turkish localization; currency/timezone and service area must remain country-aware.

## Implementation sequence

1. Audit current passenger, driver, admin, shared core, Mapbox package, workflows and backend contracts.
2. Establish shared design tokens and auth shell without changing auth providers or database.
3. Rebuild passenger booking and ride lifecycle UI around existing quote/dispatch APIs.
4. Rebuild driver offer and active-trip workflow around existing driver RPCs/tables.
5. Rebuild admin operations around existing authorized queries/RPCs.
6. Verify Mapbox public-token style/tile access and route rendering; never ship server secrets in APK.
7. Run Flutter analyze, unit/widget tests and all Android release builds.
8. Test installation and critical flows on Samsung Galaxy A07 and record device acceptance separately from CI success.

## Non-negotiable safety constraints

- No Supabase schema or data changes during visual rebuild unless separately reviewed and explicitly approved.
- No deletion or replacement of existing user, ride, fare, payment or driver data.
- No service-role/secret keys in mobile apps.
- Do not claim login, map tiles, GPS, dispatch, payment or device launch works based only on a successful APK build.
- Keep each stage in a dedicated branch/PR and retain a rollback path.
