# MOONRIDE GO — Bolt-style feature gap register
**Audit date:** 2026-11-30  
**Source branch audited:** `build/moonride-complete-classic-blue-2026-11-30`  
**Build branch:** `work/bolt-gap-closure-2026-11-30`

## Status rules
- **Present in source/backend** means implementation was located. It is not a claim that the production APK was tested.
- **Enabled** means the current Supabase feature-flag row says `is_enabled=true` and `is_available=true`.
- **Disabled / incomplete** means a flag is off or a required integration is absent.
- **In progress** means code has been added to this isolated work branch, but compilation, SQL review, deployment, and device testing are outstanding.

## Verified baseline

| Product area | Current evidence | Status |
|---|---|---|
| Passenger app | Flutter map, TomTom place search/routing, GPS, stops, quote cards, tariff selection, order/profile tabs | Present in source; runtime build not verified here |
| Passenger authentication | Email/password, phone OTP, Google sign-in, password recovery, registration screens | Present in source |
| Driver app | Driver application, vehicle details, document upload, offer accept/reject, ride lifecycle, wallet/payout request | Present in source |
| Driver GPS | Geolocator stream with Android foreground notification, wake lock and 10-second update interval | Configured; real-device/background/doze/reboot tests required |
| Driver navigation | Opens external Google Maps directions; TomTom tiles are used for map display where configured | In-app TomTom navigation missing |
| Master Admin | Passenger/driver/vehicle review, real rides, city live map, tariffs, feature flags, vouchers, wallet credits, payout queue | Present in source |
| Scoped Operations Admin | Separate city/region/country scoped read-only admin app and permission checks | Present as a fourth APK target; product decision needed on whether to retain separately |
| Tariffs | Global/country/region/city/zone structure, Batumi city plan, category and waiting rates, immutable quote snapshots | Backend structures present; current live plan needs operational acceptance test |
| Dispatch | GO ride rows, driver offers, 10 km approved/online driver eligibility, offer response and ride-status RPCs | Backend/source present; full automatic retry and load tests required |
| Wallet | Passenger and driver ledger tables, admin credit functions, ride wallet deduction/refund path | Backend present; PSP settlement is separate |
| Promotions | Voucher/redemption tables and one-use validation; tenth-ride 25% logic | Backend present; scenario tests required |
| Card payments | TBC and BOG feature flags false/unavailable; booking function explicitly blocks card until PSP/webhook setup | Not integrated |
| Payouts | Driver withdrawal request + Master Admin manual approval/paid status | Manual workflow present; bank transfer automation missing |
| SOS | Existing passenger UI dialled 112 only; no SOS persistence table or admin alert queue in the audited database | New implementation in progress on this branch |
| Help/support | No support ticket/message tables in the audited database; passenger menu explicitly reported backend not wired | New implementation in progress on this branch |
| Ratings/reviews | No ride rating/review table found in public schema | New rating migration + Passenger UI + Master Admin list drafted on work branch; SQL not deployed or tested |
| Push notifications | No general notification/token table found in public schema; realtime streams are not a substitute for OS push | Missing / not verified |
| Saved places | Passenger profile UI marks cloud-synced saved addresses unavailable | Missing |
| User preferences | Language/notification preference persistence marked unavailable in UI | Missing |
| Scheduled rides | UI has date/time selection; `ride.scheduled` feature flag is disabled | Disabled; end-to-end backend flow must be verified |
| Trip sharing | `safety.trip_share` feature flag disabled | Not active |
| Add-on services | Luggage, child seat, pets, airport meet, air conditioning, quiet ride and temperature flags disabled | Not active |
| Tips | `ride.tips` flag disabled | Not active |
| International rollout | Country/region/city and currency architecture exists, but current data shows only one country, one region and one city | Architecture present; international data and price/timezone/GPS-zone tests missing |

## Current feature-flag state (live Supabase read)

Enabled and available:
- `ride.booking_dispatch`, `ride.quote`, `ride.multiple_stops`
- `payment.cash`, `payment.wallet`, `driver.payouts`
- `promos.vouchers`, `loyalty.10th_ride`
- `pricing.demand`, `pricing.dynamic`, `pricing.manual`, `pricing.weather`
- `safety.sos`

Disabled or unavailable:
- `payment.tbc`, `payment.bog`
- `ride.scheduled`, `safety.trip_share`, `tracking.live`, `ride.tips`
- add-ons: air conditioning, airport meet, child seat, luggage, pets, quiet ride, temperature
- `ai.assistant`, `ride.staff_go`
- `loyalty.10ride25` and `promo.vouchers` are legacy/alternate keys; active GO keys are `loyalty.10th_ride` and `promos.vouchers`.

## In-progress build: Ride ratings

Changes on `work/bolt-gap-closure-2026-11-30`:
1. Draft `go_ride_ratings` table with one rating per participant per ride, 1–5 stars, bounded comment and immutable ride link.
2. Authenticated RPC derives author identity/role from the session; only the passenger or assigned driver can rate the other participant after ride completion.
3. Direct client writes are revoked; RLS limits reads to author, rated participant and Master Admin.
4. Passenger Orders UI now offers a driver-rating dialog for completed rides with an assigned driver.
5. Master Admin ride operations page includes a latest-ratings review list and remains usable before migration deployment.
6. Separate SQL permission and negative-test draft.

**Not yet done:** migration not applied; passenger/driver staging tests, abuse/moderation/reporting flow, and APK build/device verification remain outstanding.

## In-progress build: SOS + Support

Changes on `work/bolt-gap-closure-2026-11-30`:
1. Draft SQL for `go_sos_alerts`, `go_support_tickets`, `go_support_messages`.
2. RLS read isolation; writes are only through authenticated, guarded RPC functions.
3. SOS creation validates the signed-in passenger/driver, optional active ride ownership, coordinates, and the `safety.sos` feature flag.
4. Admin-only SOS status handling.
5. Passenger/driver support centre UI, support conversations, and Master Admin inbox UI.
6. Draft privilege/RLS/negative-test script.

**Not yet done:** SQL has not been applied to Supabase; Flutter analyze/test and APK build have not yet been confirmed; no live SOS or support record has been created; push alerts to an admin whose app is closed are not included in this first milestone.

## Remaining build sequence

### 1. Safety and support (current)
- Review and test the SQL draft in a non-production Supabase environment.
- Add user-to-user isolation tests, active-ride ownership tests, role escalation tests, duplicate SOS/throttling, and immutable event history.
- Build and verify Passenger, Driver and Master Admin APKs.
- Add push escalation for urgent SOS; Realtime-only admin screen is insufficient when the admin app is closed.

### 2. Driver identity and onboarding
- Add phone OTP and full registration flow to MoonrideDrive.
- Securely create a driver-role account; never allow a client to self-assign `driver` or `master_admin`.
- Connect driver application, document submission, approval and vehicle assignment end-to-end.
- Verify account recovery and Google sign-in on real Android devices.

### 3. Trip experience completeness
- Add passenger/driver trip ratings, comments and admin moderation.
- Add trip receipts/invoices and downloadable ride history.
- Add saved home/work/favourite places and persisted language/notification settings.
- Complete scheduled booking and Trip Share flows before enabling their flags.
- Add clear cancellation windows/fees and passenger/driver no-show handling tests.

### 4. Live operations and navigation
- Add in-app TomTom driver navigation, route recalculation, traffic and arrival guidance.
- Verify driver GPS through screen lock, app backgrounding, Android Doze, network loss/recovery and process restart.
- Verify dispatch retries, offer expiry, radius expansion, no-driver messaging, and notification delivery at scale.
- Enable `tracking.live` only after privacy and device tests pass.

### 5. Payments and finance
- Integrate TBC and BOG using official merchant credentials, server-side payment intents, signed webhooks, idempotency, refunds and reconciliation.
- Keep card flags off until sandbox and production settlement checks pass.
- Add passenger receipt records, driver earnings statements and audit-grade payout reconciliation.

### 6. Product and admin completion
- Finish add-ons, tips, family/business profiles and STAFF GO only where explicitly needed; keep disabled features hidden until complete.
- Complete scoped Operations Admin permissions or merge its role into the Master Admin product without removing the existing app prematurely.
- Add push notification preferences, consent/privacy controls, and audit trails.
- Complete currency, timezone, country/region/city/zone and service-boundary tests.

### 7. Security, QA and release
- Review every SECURITY DEFINER function for explicit role/ownership validation and least-privilege EXECUTE grants.
- Resolve the critical `public.spatial_ref_sys` RLS advisory safely; do not blindly turn on RLS without a PostGIS compatibility plan.
- Review permissive-policy overlap and indexes.
- Add driver/admin/core automated tests, backend negative tests and staging integration tests.
- Build all APKs and verify install/launch/login/order/driver/admin workflows on physical Android devices.
- Only mark a milestone complete after its test evidence and artifact are available.

## Critical audit finding
Supabase Security Advisor reports `public.spatial_ref_sys` with RLS disabled. This table is commonly used by PostGIS; remediation must be designed and tested rather than blindly enabling RLS and breaking spatial lookups.
