# MOONRIDE GO — 30-Day Public Pilot Specification

Status: User-approved product requirements
Approved on: 2026-11-29
Target area: Batumi, Georgia
Baseline: Preserve the existing `go-passenger-flutter` Passenger Android app and its current architecture. This specification does not authorize a rebuild or replacement.

## 1. Approved pilot decisions

| Area | Approved decision |
|---|---|
| Pilot audience | Public pilot |
| Pilot duration | 30 days |
| Initial service area | Batumi only |
| Map provider | Compare TomTom, Google Maps, and Mapbox before selecting the pilot provider |
| Driver navigation | External navigation app; keep MOONRIDE route and order context in MoonrideDrive |
| Map appearance | Dark navy / dark map style |
| Languages | Georgian, English, Russian, Turkish |
| Booking and payment | Simulated orders only; no real ride dispatch and no real money collection during this pilot |
| Traffic | Use traffic-aware routing / traffic-aware ETA where supported by the selected provider and available in the free trial |

## 2. Existing product requirements to preserve

- Three connected apps: Passenger (MoonrideGo), Driver (MoonrideDrive), and MOONRIDE ADMIN.
- Existing Passenger visual identity, map-centered home screen, dark navy surfaces, blue active controls, logo, and three bottom tabs (Home, Orders, Profile).
- GPS-based current location; pickup, destination, map pin selection, and intermediate stops.
- Route distance, estimated duration, and fare options for ECONOM, ECONOM+, COMFORT, COMFORT+, XL, and PREMIUM.
- Do not expose MINIVAN or GROUP RIDE categories.
- Keep quote records distinct from actual ride/order records.
- Driver identity, vehicle details, and live tracking are shown only for a genuinely active ride.
- Supabase, SQL, API names, internal database records, keys, and developer diagnostics must never appear in Passenger or Driver customer-facing UI.
- Keep all current security checks and server-side fare/booking validation. Do not bypass backend controls to make a demo appear functional.

## 3. Public pilot safety boundary

“Public pilot” means the Passenger app may be distributed to invited or public testers in Batumi after the release checks pass. During this pilot:

- Users may register, sign in, view the map, select locations, request route/fare quotes, and exercise the simulated order flow.
- Simulated orders must be clearly identified as test activity in the user experience, without presenting a fake driver assignment, fake live tracking, or false completed ride.
- No real dispatch, driver matching, real ride acceptance, payment capture, wallet debit, or cash collection is enabled by this pilot specification.
- Payment UI must not imply that TBC, Bank of Georgia, Wallet, or cash payments have been processed.
- A production booking/payment launch requires a separate approval after backend, driver, vehicle, payment-provider, support, and safety checks.
- Public distribution must not begin until privacy, access control, abuse prevention, support contact, and operational readiness are reviewed.

## 4. Map provider comparison

Compare TomTom, Google Maps, and Mapbox against the same Batumi test routes and the same Android device/network conditions.

Evaluation criteria:
1. Coverage and street/address quality in Batumi and nearby settlements.
2. Geocoding, reverse geocoding, place search, and POI quality.
3. Route correctness, multi-stop support, ETA, and traffic-aware route/ETA behavior.
4. Map rendering quality, dark styling, labels, and map interaction performance.
5. Android/Flutter integration effort and compatibility with the current app.
6. Free-trial eligibility, quotas, overage behavior, attribution, commercial-use terms, and whether a payment card is required.
7. API-key restrictions, mobile-key exposure model, and server-side key separation.
8. Reliability under poor mobile connectivity and graceful error handling.

Current baseline: the existing Passenger app already renders TomTom Orbis dark raster tiles in Flutter Map, uses TomTom Search / reverse geocoding, and sends route quote requests to the existing Supabase `quote-route` Edge Function. The README states that server-verified route legs are calculated by the Edge Function. Preserve this implementation while comparing alternatives; do not migrate providers until the comparison is documented and approved.

## 5. Languages

The pilot must support Georgian, English, Russian, and Turkish across customer-facing Passenger flows. This includes navigation labels, authentication, validation and service messages, route/quote UI, simulated order states, profile, and support-facing messages. Do not translate internal database values or expose internal technical identifiers.

Language selection should be user-controlled, with a sensible device-locale default and Georgian as the fallback.

## 6. Driver navigation

For the pilot, MoonrideDrive retains the MOONRIDE order and route context and opens the user's selected external navigation app for turn-by-turn guidance. Provide a safe fallback when no compatible navigation app is installed. Do not claim that an external navigation app is installed or that navigation started unless Android confirms the launch.

## 7. Free pilot operating limits

- Use eligible free/trial tiers only during the pilot.
- Record and monitor provider quota consumption and billing thresholds.
- Configure budget/quota alerts where available; never assume “free” means unlimited.
- Stop or gracefully degrade optional map/search/traffic calls before unexpected paid usage; never silently switch to a paid provider.
- Confirm each provider's current terms, attribution, commercial-use permission, and overage behavior before public distribution.
- No paid plan or payment method is to be added without the user's explicit approval.

## 8. Implementation plan (audit before each change)

### Phase A — Baseline and readiness audit
- Reconfirm branch head, latest Passenger workflow run, artifact status, and source tree.
- Run Flutter analyze and existing tests; identify the current test coverage and build blockers.
- Audit map tiles, Search, reverse geocoding, quote-route, traffic-aware routing, key handling, and Android permissions.
- Audit the current simulated-order boundary and confirm no code path can create or dispatch a real ride during pilot mode.
- Audit visible strings for internal Supabase/API/SQL/secret/configuration details.

### Phase B — Provider comparison
- Prepare a Batumi route test set (central streets, old town, new boulevard, airport corridor, and a multi-stop route).
- Compare TomTom, Google Maps, and Mapbox on the criteria in Section 4, including free-tier terms.
- Present measured findings and a recommendation for user approval before changing the map provider.

### Phase C — Passenger pilot readiness
- Add the four-language localization without replacing the existing UI or changing its agreed design.
- Ensure all technical diagnostics remain in developer logs only; display short, user-friendly messages.
- Implement/verify simulated order states with no real dispatch or payment side effects.
- Verify traffic-aware route/ETA behavior from the selected provider; if unavailable on the free tier, disclose that and do not claim traffic is included.
- Add quota-aware failure handling and non-misleading fallback states.

### Phase D — Driver and admin pilot readiness
- Verify external navigation handoff and fallback behavior.
- Ensure Driver sees only genuine driver/order data and Admin can identify pilot/test activity.
- Verify role checks, account status, RLS, and server-side enforcement before public distribution.

### Phase E — Release checks
- Run automated tests, Flutter analysis, and GitHub Actions release build.
- Verify the exact APK artifact from the successful run.
- Test installation and key flows on real Android devices.
- Run a controlled end-to-end pilot rehearsal before opening public access.

## 9. Backend change discipline

No Supabase schema, data, function, policy, secret, or production flag may be changed as part of this specification alone. Any backend change requires a separate read-only audit, written change plan, explicit user approval, and one SQL statement at a time in Supabase SQL Editor. Never repeat already verified SQL or delete/overwrite data without a demonstrated need and explicit approval.

## 10. Release gates and unresolved confirmations

Public pilot release remains blocked until the following are verified:
- Map provider comparison completed and user-approved.
- TomTom mobile key and Supabase Edge Function key are independently verified, or replacement provider keys are verified.
- Google OAuth configuration is tested end-to-end if Google sign-in remains enabled.
- Four-language customer-facing UI is implemented and reviewed.
- Simulated orders are isolated from real dispatch and payment.
- Traffic-aware routing/ETA is tested and its provider plan supports it.
- Privacy, support, abuse prevention, and public distribution readiness are reviewed.
- APK build and artifact are verified, and real Android device testing passes.

This document records product intent. It is not evidence that any listed feature, integration, or release gate has already been implemented or tested.
