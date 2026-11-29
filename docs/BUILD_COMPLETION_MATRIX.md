# MOONRIDE GO — Build Completion Matrix

Branch: `build/moonride-complete-classic-blue-2026-11-30`

This is the source-of-truth checklist for the rebuild. A feature is **not complete** merely because a table, RPC, screen, or feature flag exists. Completion requires the app, backend authorization, real data flow, error handling, automated tests, and a real-device/end-to-end check where applicable.

## Status legend

- `EXISTS — VERIFY`: source/schema is present; runtime behavior is not yet proven.
- `PARTIAL`: some layers exist; required production behavior is missing.
- `MISSING`: no complete implementation has been confirmed.
- `BLOCKED`: depends on credentials, provider approval, real fleet data, or a backend/security change.
- `VERIFIED`: automated and real integration checks have passed. Do not use until evidence is recorded.

## Current baseline discovered on 2026-11-30

- GitHub repository: `davitberidze7778-create/moonride-go`.
- A Bolt-style Flutter implementation branch already exists; this rebuild branch is based on `work/bolt-style-rework-2026-11-26` so existing work is retained rather than discarded.
- Flutter apps exist under `apps/passenger`, `apps/driver`, `apps/admin` (global Master Admin), and `apps/operations_admin` (scoped city/region/country Admin); shared code exists under `packages/moonride_core`.
- Driver, Operations Admin and Master Admin APKs built successfully in GitHub Actions run `46307813063` (analyze, tests, release build and artifact upload all passed). Passenger is in a newer build/test cycle. APK build success is not proof of installation, runtime correctness or a complete ride.
- The global Master Admin APK is gated to `master_admin`. A separate `admin` role, private scoped memberships, permission checks and Master Admin assign/list/revoke RPCs now exist. The scoped Operations Admin APK is read-only and requires an active membership.
- The shared Flutter theme and Passenger theme now use the agreed Classic Blue light-surface design. Visual review and small-screen real-device checks remain.
- Supabase project `ewdkhekztkzugrmsknay` has GO tables and four active Edge Functions: `quote-route`, `moonride-app`, `staff-go-quote`, and `staff-go-dispatch`.
- The public schema contains GO ride/quote, tariff, driver, vehicle, payment, wallet, voucher, payout, feature-flag, location, and STAFF GO tables. Presence is not proof of a working workflow.
- Current feature-flag snapshot: ride quote, booking/dispatch, multiple stops, cash, and Wallet are enabled/available; TBC is disabled/unavailable; scheduled rides are disabled/unavailable. Provider settlement and Wallet end-to-end behavior still require verification.
- Existing data snapshot: 3 passenger profiles, 1 driver profile, 1 master-admin profile; 0 vehicles, 0 GO rides, 0 ride quotes, and 0 driver live-location rows. There is no live fleet with which to prove dispatch.
- Existing fare categories for the passenger app: ECONOM, ECONOM+, COMFORT, COMFORT+, XL, PREMIUM. MINIVAN and GROUP RIDE must remain hidden from ordinary passenger booking.

## A. Passenger — MoonrideGo

| Capability | Current status | Completion requirement |
|---|---|---|
| Classic Blue UI and M + pin identity | PARTIAL | Shared Classic Blue theme is applied to Passenger, Driver, Operations Admin and Master Admin; verify every screen and small Android layouts on devices |
| Splash and onboarding | EXISTS — VERIFY | Branded launch, loading state, no misleading status text |
| Phone registration/login | PARTIAL | Phone OTP UI and Supabase signInWithOtp/verifyOTP flow implemented; configure SMS provider, resend limits, abuse protection and verify real-number login |
| Email/password registration/login | EXISTS — VERIFY | Confirm email policy, validation, errors, logout |
| Google sign-in | PARTIAL | Verify Android OAuth client IDs, Supabase provider, real-device login |
| Password reset | EXISTS — VERIFY | Deep link / recovery flow and new-password update on device |
| Profile and contact details | PARTIAL | Edit, validation, verified phone, account status |
| GPS permission and current location | EXISTS — VERIFY | First-use permission, denied/permanently denied states, location accuracy |
| TomTom map and attribution | EXISTS — VERIFY | Valid key, map tiles, Batumi coverage, fallback/error handling |
| Pickup and destination search | EXISTS — VERIFY | Search suggestions, selection, reverse geocode, pin drag |
| Multiple stops | EXISTS — VERIFY | Stop order, edit/remove, route-leg integrity |
| Route distance and ETA | PARTIAL | Server-verified TomTom route, fastest route, errors/timeouts |
| Six fare categories and quotes | PARTIAL | Correct tariff snapshot, expiry, no stale quote, no hidden categories |
| Fare selection and quote confirmation | PARTIAL | Revalidate quote and selected category server-side |
| Booking request and dispatch | PARTIAL | Atomic booking exists; matching now requires an active approved driver, fresh GPS and an approved vehicle in the requested category; real ride test remains |
| Driver search and no-driver flow | PARTIAL | Radius expansion 10→20→35→50 km, offer expiry and terminal no-driver state implemented; pg_cron server worker runs every minute; real fleet test remains |
| Driver profile, car, plate, photo | PARTIAL | Only show assigned driver/approved vehicle for active ride |
| Live driver tracking | PARTIAL | Passenger-owned active-ride RPC, 90-second freshness filter, 10-second app polling and TomTom driver marker implemented; real driver ride/reconnect test remains |
| In-app call/chat | MISSING | Masked calling or safe contact relay, chat and moderation |
| Cash payment | EXISTS — VERIFY | Correct payment state, driver collection and reconciliation |
| TBC card payment | BLOCKED | Provider contract, tokenization, webhook signature, refunds, reconciliation |
| Bank of Georgia card payment | BLOCKED | Provider contract, tokenization, webhook signature, refunds, reconciliation |
| Moonride Wallet | PARTIAL / VERIFY | Ledger, balance, credit authorization, debit, refund, idempotency |
| Vouchers/promocodes | PARTIAL | Master-admin creation, fixed/percent, one redemption per passenger |
| 10th ride 25% loyalty | EXISTS — VERIFY | Correct completed-ride counter, reservation, expiry and reversal rules |
| Ride history and receipts | PARTIAL | Real status timeline, final fare, payment status, receipt |
| Cancellation and refunds | PARTIAL | Wallet-funded cancellations now create an idempotent full ride_refund ledger credit and set payment_status=refunded; real wallet debit→cancel→refund test remains |
| Ratings and feedback | MISSING / VERIFY | One rating per completed ride, moderation, driver feedback |
| Tips and driver gratuity | MISSING | Payment/ledger rules and driver payout treatment |
| Scheduled rides | BLOCKED | Booking window, reminders, dispatch schedule and cancellation policy |
| SOS / 112 | PARTIAL / VERIFY | Device dialer, emergency details, incident audit |
| Trusted contacts and trip sharing | MISSING | Consent, expiring secure links, contact controls |
| Pickup PIN / ride verification | MISSING | Secure PIN generation, attempt limits, driver verification |
| Support tickets and notifications | PARTIAL | Ticket lifecycle, push notifications, delivery state |
| Favorites (home/work), language and accessibility | MISSING / PARTIAL | Saved places, Georgian/English/Russian, accessible UI |
| Country/city currency and timezone | PARTIAL | Currency, locale, timezone and service-zone rules per city |

## B. Driver — MoonrideDrive

| Capability | Current status | Completion requirement |
|---|---|---|
| Classic Blue UI | PARTIAL | Consistent light Classic Blue design |
| Registration and sign-in | EXISTS — VERIFY | Phone/email/Google as approved, recovery and role gate |
| Driver application | EXISTS — VERIFY | Complete profile, city, identity and review state |
| Identity/document upload | PARTIAL | Secure Storage upload, file validation, replace/expiry/review |
| Vehicle registration | EXISTS — VERIFY | Vehicle details, plate, capacity, photos and ownership |
| Vehicle approval and category assignment | EXISTS — VERIFY | Admin review and allowed category mapping |
| Online/offline toggle | PARTIAL | App reads own location through go_get_my_driver_presence RPC; server acceptance validates approved driver, matching vehicle, city and fresh online GPS; full GPS lifecycle test remains |
| Background GPS | PARTIAL | Foreground service, background permission, battery and reconnect |
| Fresh-location heartbeat | PARTIAL | Server freshness threshold, stale location auto-offline |
| Incoming ride offers | PARTIAL | Matching approved vehicle is attached to the offer; acceptance validates active driver, city, fresh online GPS and vehicle category; real-time offer and race tests remain |
| Fare and trip details before acceptance | PARTIAL | Correct quote snapshot and privacy-safe disclosure |
| Auto-accept and request preferences | MISSING / VERIFY | Explicit opt-in, filters, timeout and safety controls |
| Navigation to pickup/destination | PARTIAL | TomTom route handoff / in-app navigation and rerouting |
| Ride lifecycle | EXISTS — VERIFY | accepted → arriving → arrived → in_progress → completed |
| Pickup PIN | MISSING | Validate before starting passenger trip |
| Passenger call/chat | MISSING | Privacy-safe communication |
| Earnings and commission | PARTIAL | Daily/weekly/monthly ledger-based summaries |
| Driver wallet and payout request | PARTIAL | Maturity window, payout status, bank details security |
| Bonuses, tips and incentives | MISSING / VERIFY | Auditable eligibility and ledger entries |
| Heatmap / busy zones | MISSING | Aggregated privacy-safe demand data |
| Scheduled rides | BLOCKED | Same scheduled booking/dispatch dependency as Passenger |
| SOS and safety tools | MISSING / PARTIAL | Emergency contact, incident creation, trip sharing |
| Ratings and support | MISSING / PARTIAL | Driver rating view, dispute and support ticket |
| Shift/time and fatigue controls | MISSING | Configurable safe working limits and alerts |

## C. Operations Admin — scoped administrator

**This is a separate missing product capability. Do not grant a city admin the current Master Admin screen.**

| Capability | Current status | Completion requirement |
|---|---|---|
| Dedicated admin role | PARTIAL | Scoped `admin` role and membership table exist; validate all direct-table policies and real cross-city denial with a scoped test account |
| Admin web/mobile workspace | PARTIAL | Separate read-only scoped Operations Admin Flutter app built successfully in run `46307813063`; real scoped-account and device tests remain |
| Admin invitations and activation | PARTIAL | Master Admin UI can promote an existing active account and assign/revoke country/region/city scope; automated invite and MFA flow remain missing |
| Permission matrix | PARTIAL | Membership permissions are stored and validated; the new read RPCs enforce them; add write RPCs and review remaining direct-table RLS policies |
| Passenger management | PARTIAL | Search, profile, suspend/restore, scoped access |
| Driver and vehicle review | PARTIAL | Document preview, approve/reject, reason, audit |
| Live operations dashboard | PARTIAL | Read-only city dashboard and online-driver GPS RPCs exist; real driver data and device tests remain |
| Live map | PARTIAL | Real-time driver and ride layers, city/zone boundaries |
| Dispatch intervention | PARTIAL | Reassign/cancel/escalate with reason and audit |
| Tariff editing | PARTIAL | Versioned plans, overlap prevention, preview and rollback |
| Surge/weather overrides | PARTIAL | Time/zone/category limits, expiry and audit |
| Payment/refund operations | MISSING / PARTIAL | PSP reconciliation, refunds, dispute handling |
| Driver payout operations | PARTIAL | Review, approve/reject, maturity and audit |
| Voucher and loyalty operations | PARTIAL | Scoped creation only if explicitly granted |
| Support and incident queue | MISSING | Ticket assignment, SLA, escalation and notes |
| Reports and exports | PARTIAL | Scoped and privacy-safe analytics |
| City/zone controls | PARTIAL | Assigned scope only |
| Feature switches | PARTIAL | Only allowed feature keys; reason and audit |
| Admin audit history | PARTIAL | Membership assignment/update/revocation audit exists; all operational admin actions still need audit events |

## D. Master Admin — global control plane

| Capability | Current status | Completion requirement |
|---|---|---|
| Master Admin sign-in and role gate | EXISTS — VERIFY | MFA, recovery, session protection and device test |
| Global dashboard | PARTIAL | Real global KPIs; no invented data |
| Admin creation and permission assignment | PARTIAL | Master Admin UI can promote an existing active account, assign city/region/country read permissions, list memberships and revoke scope; invitation/MFA still missing |
| Country/region/city hierarchy | PARTIAL | Global create/edit/disable with validation |
| Service zones and geofences | PARTIAL | Polygon/radius editor, versioning and driver eligibility |
| Global tariff policy | PARTIAL | City/country plans, versions, audit and rollback |
| Commission policy | PARTIAL | Country/city/category overrides and effective dates |
| PSP/payment configuration | MISSING / BLOCKED | Provider credentials through secrets, webhook verification |
| Wallet controls | PARTIAL | Admin credit only, own-ride use, ledger and full audit |
| Voucher/loyalty master controls | PARTIAL | Create, pause, usage limits, analytics |
| Driver/passenger global controls | PARTIAL | Search, suspension, appeals, role-safe actions |
| Dispatch policy | PARTIAL | Category-matched offers, 10→20→35→50 km radius expansion, 45-second offer expiry and server-side pg_cron retry worker exist; real dispatch test remains |
| Safety policy | MISSING / PARTIAL | SOS escalation, pickup PIN, incidents, safety settings |
| Feature-flag control plane | PARTIAL | Global and scoped overrides, kill switches, audit |
| Finance and reconciliation | MISSING / PARTIAL | Gross/net, commission, PSP settlement, cash collection, payouts |
| Audit/security center | MISSING / VERIFY | Privileged-action logs, auth events, key rotation, anomaly review |
| Internationalization controls | PARTIAL | Local currency, language, timezone, tax and legal settings |
| System health and monitoring | MISSING | Edge Function errors, latency, queue depth, alerting |

## E. Shared backend and integrations

| Capability | Current status | Completion requirement |
|---|---|---|
| Supabase project and GO schema | EXISTS — VERIFY | Full table, constraint, index, trigger and relationship audit |
| Auth and profile creation | EXISTS — VERIFY | Role-safe signup, session and account lifecycle |
| Scoped admin role/RLS | PARTIAL | Dedicated role, private membership table, permission helper and scoped read RPCs exist; remaining direct-table RLS and cross-scope negative tests remain |
| Ride quote Edge Function | EXISTS — VERIFY | TomTom server key, validation, quote source, expiry |
| Ride dispatch worker | PARTIAL | SQL dispatch RPC plus protected pg_cron worker scheduled every minute; STAFF GO Edge Function is separate; real fleet dispatch and concurrency test remain |
| Realtime ride updates | PARTIAL | Authenticated channel authorization and reconnect |
| Driver location pipeline | PARTIAL | Own-presence RPC, geospatial search and passenger-owned active-ride location RPC with freshness/privacy checks; real GPS device test remains |
| Tariff engine | EXISTS — VERIFY | Boundary, overlap, wait-time and negative tests |
| Ride lifecycle and event history | EXISTS — VERIFY | Allowed transitions and immutable event log |
| Payment provider adapters | MISSING / BLOCKED | PSP integration, webhook verification, reconciliation |
| Wallet ledger | PARTIAL / VERIFY | Existing debit ledger plus idempotent full refund on wallet-funded cancellation; full end-to-end and reconciliation tests remain |
| Storage security | EXISTS — VERIFY | Document bucket policies, MIME/size checks and signed access |
| Push notifications | MISSING / VERIFY | FCM/APNs setup, tokens, retries and delivery logs |
| SMS/OTP provider | BLOCKED | Provider setup, rate limiting and abuse controls |
| Observability | MISSING / PARTIAL | Structured logs, metrics, alerts and error reporting |
| Backups and recovery | MISSING / VERIFY | Backup policy, restore drill and retention |
| Data retention/privacy | MISSING / VERIFY | PII minimization, deletion/export, retention schedule |
| API secrets | BLOCKED / VERIFY | Separate client publishable key and server-only secrets |
| Automated backend tests | PARTIAL | RLS, RPC, trigger, concurrency and negative tests |
| End-to-end test environment | MISSING | Test users, test drivers, test city, safe payment sandbox |

## F. Non-negotiable release gates

A Passenger/Driver/Admin APK is not called production-ready until:

1. Flutter analyze and unit/widget tests pass for all apps.
2. Android APK builds and installs on a real supported device.
3. Auth flows pass on device for each role.
4. TomTom map, search, reverse geocode and route quote pass in Batumi.
5. One complete test ride passes: passenger quote → booking → driver offer → accept → arrive → pickup verification → in progress → complete.
6. Payment state and ledger reconcile; no live card processing until PSP approval and signed webhooks are verified.
7. RLS/RPC authorization tests prove a passenger, driver, scoped admin and master admin cannot access each other's unauthorized data.
8. Location freshness, offline driver, no-driver, duplicate request, cancellation, refund and network-loss scenarios pass.
9. Safety and support flows have real destinations and auditable incident records.
10. Admin actions, tariff changes, refunds, payouts and account suspensions are audited.

## Execution order

1. Preserve current implementation and work only on this rebuild branch.
2. Correct the Classic Blue design system and align all three existing apps.
3. Finish the Passenger booking and quote journey.
4. Finish Driver onboarding, vehicle/document workflow, presence and ride lifecycle.
5. Build the missing scoped Operations Admin and the global Master Admin separation.
6. Complete backend authorization, dispatch, payments, Wallet, safety and notifications.
7. Run the end-to-end test matrix and record evidence.
8. Build and distribute pilot APKs only after the relevant release gates pass.

Never mark an item `VERIFIED` without a test result, workflow run, SQL evidence, or device-test evidence attached to the work log.
