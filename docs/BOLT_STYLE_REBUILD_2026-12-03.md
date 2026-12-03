# MOONRIDE GO — Bolt-style product rebuild

**Date:** 2026-12-03  
**Working branch:** `work/moonridego-finish-2026-12-02`  
**Product apps:** MoonrideGo (Passenger), MDriver (Driver), MOONRIDE (Admin)

## Product objective

Build MOONRIDE GO as a complete ride-hailing platform with a Bolt-like passenger experience, not as a branded demo. The three Android apps share one Supabase GO backend, one identity model, one design system, one map abstraction, and one ride/quote/dispatch lifecycle.

## Brand source of truth

- Use the supplied MOONRIDE emblem: deep navy rounded-square background, silver dimensional M, gold/yellow location pin above the M valley, subtle electric-blue rim.
- The same SVG asset is used by Android launcher icons and all three app splash screens.
- Product names are fixed: **MoonrideGo**, **MDriver**, **MOONRIDE**.
- The previous five-second fixed splash is removed. Supabase initialization completes before the app starts; the brand animation is a short visual transition, not a fake loading delay.
- App content loads from actual state: session/profile, feature flags, service coverage, tariff, and current location. A failed GPS permission or network call must have a user-facing recovery state, not a technical error or fake route.

## Passenger app — MoonrideGo

### Home / ride request

- Full-screen dark map with a Bolt-style bottom sheet; visible pickup and destination inputs; map-tap selection; multiple stops.
- Show actual pickup location, selected destinations, estimated km/minute and fare only when a valid quote is received from the quote service.
- Search suggestions must be debounced/session-aware. Do not issue a request for every keystroke.
- Show recent and saved destinations only from Moonride-owned data. Keep provider-supplied temporary search results ephemeral until a license explicitly permits storage.
- Show only the approved ride categories: ECONOM_GO, ECONOM_PLUS_GO, COMFORT_GO, COMFORT_PLUS_GO, XL_GO and PREMIUM_GO. Do not show GROUP_RIDE_GO or MINIVAN_GO.
- Fare quotes are time-limited. Display expiry and refresh the quote if origin, destination, stops, category, tariff or traffic conditions change.
- Booking lifecycle must cover request, dispatch, matched driver, driver arrival, trip start, completion, cancellation and receipt.
- Bottom navigation remains HOME / ORDERS / PROFILE. SOS and trip safety details become prominent only for an active booking.

### Startup sequence

1. Initialize local config and Supabase before `runApp`.
2. Restore the auth session and load the passenger profile.
3. Fetch service coverage, enabled categories, active tariff and trial/payment flags.
4. Resolve GPS state and request permission only when needed; do not block the entire UI indefinitely.
5. Load the map only after a valid provider configuration is present; keep pickup/destination inputs accessible during loading.
6. Load quote options only from the verified quote service. Never invent distance, ETA, driver availability or a fare.

## Driver app — MDriver

- Driver onboarding, phone authentication, profile and vehicle documents.
- Online/offline state guarded by driver and vehicle approval.
- Real GPS presence updates and permission handling, including background/foreground behavior and visible location notification.
- Incoming offer card with pickup, destination, route, distance, fare and expiry; accept/reject must use the backend RPC lifecycle.
- Active trip states: accepted → driver arriving → arrived → in progress → completed; cancellation and lost connection states must reconcile with backend.
- Map shows current driver, pickup, destination, stops and active route. External navigation remains a replaceable adapter; do not hard-code a single third-party app URL.
- Earnings, MOONRIDE Wallet and payout requests remain connected to the same backend and ledger.

## Admin app — MOONRIDE

- Master Admin-only access and server-enforced authorization.
- Live operational dashboard: current rides, available/online drivers, pending approvals and active service areas.
- Passenger, driver, vehicle and document review; search/filter; account suspension and approval actions.
- Tariffs, categories, waiting rules, service coverage, vouchers, trial flags and Staff GO operations.
- Finance screens must distinguish simulated trial payments from real bank processing. Do not enable real-money checkout without credentials, contracts and sandbox verification.
- Admin live map is the same shared Mapbox renderer; it must not keep a separate map-provider implementation.

## Shared architecture

- **Presentation:** app screens, loading/error/empty states and navigation.
- **Domain:** stable coordinates, place selection, route legs, fare quote, ride, driver offer, tariff, payment and wallet models.
- **Repositories:** Supabase queries/RPCs and local state; UI must not own backend authorization decisions.
- **Services:** GPS/location, geocoding/search, directions, push notifications and external navigation.
- **Map rendering:** one provider adapter used by all apps. Map display never decides fare, dispatch or trip state.
- **Server authority:** quote calculation, fare snapshot, dispatch, payments, wallet and role permissions remain server-owned. Client values are inputs, not trusted totals.
- **International setup:** derive country/city/service area from GPS and backend coverage. Do not hard-code Batumi, GEL or Asia/Tbilisi as global defaults.

## Mapbox decision and legal gate

Mapbox is the selected map SDK direction, but it is **not cleared for vehicle-app testing or production merely by creating a free account and a public token**.

Mapbox's published Terms of Service state that an application related to vehicle usage requires a separate development license for non-production use and a separate commercial license for production use under an active order. MOONRIDE GO is a ride-hailing/vehicle-use application. Obtain written licensing guidance from Mapbox before enabling live Mapbox services.

Further checks before connecting live routing/search:
- Confirm Georgia/Batumi map, geocoding, POI and road coverage with real account credentials.
- Confirm the current 2026 Product Terms for retention/storage of geocoding, POI and navigation results. Do not persist provider results or route geometry until the applicable license permits it.
- Mapbox's Geocoding API v6 has a permanent mode, while Search Box results are temporary-use only; permanent geocoding also has billing/account prerequisites. POI search therefore needs a compliant design and cannot be treated as an unrestricted durable location database.
- Mapbox's `driving-traffic` profile falls back to standard driving in areas without traffic coverage. Do not promise live traffic in Batumi until tested.
- Client public token is a build-time configuration; never commit a token. Any server-only token belongs in Supabase secrets. Do not put a secret `sk.` token in an APK.

Until the license and coverage gates are cleared, keep all map/routing/search interfaces provider-neutral and do not deploy or enable Mapbox production requests.

## Release acceptance gates

- All three apps analyze and pass unit/widget tests from the same commit.
- Three release APK artifacts are available with correct names, shared launcher icon and version 1.1.0+102.
- Install each APK on a physical Android device and record launch, sign-in, GPS permission, backend connection and the relevant Passenger/Driver/Admin workflow.
- Verify app signing-key continuity before telling the user an APK can update an older installation. If the signing key differs, a clean uninstall may be required and can remove local app data.
- Verify real end-to-end rides only with isolated fixtures and at least one approved test driver/vehicle. Do not fabricate live driver or route evidence.
- No production SQL, Edge Function deployment, secret addition, default-branch merge or data deletion without separate review and the required explicit approval.
