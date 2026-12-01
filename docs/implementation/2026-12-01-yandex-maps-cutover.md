# MOONRIDE GO — Yandex Maps cutover (2026-12-01)

## Scope

This work is isolated to `work/bolt-gap-closure-2026-11-30`.

- Passenger and Driver use the shared `moonride_maps` Flutter package and Yandex MapKit.
- Passenger address search/reverse-geocoding and fare-route calculations use Yandex Edge Function helpers.
- STAFF GO destination search and route quotes use the same Yandex services.
- Driver's current navigation handoff opens Yandex Navigator using a route deep link. This is **not** the embedded NaviKit voice-guidance screen yet.
- Admin and Operations Admin do not depend on `moonride_maps`; their app source and UI are not changed by the map cutover.
- Existing GO tariff calculations and ride quote/order tables are retained.

## Keys required

Never commit keys to source control.

### GitHub Actions repository secret

- `YANDEX_MAPKIT_API_KEY` — used to initialize the native Yandex MapKit inside Passenger and Driver APKs.

### Supabase Edge Function secrets

- `YANDEX_GEOCODER_API_KEY` — used for address lookup and reverse-geocoding.
- `YANDEX_ROUTER_API_KEY` — used for road route geometry, distance and ETA in fare calculation and STAFF GO quotes.

These are separate product entitlements. Verify that the Yandex account has enabled the corresponding services and that the license/quotas are suitable for a ride-hailing service before deploying the Edge Functions.

## NaviKit activation

Yandex documents NaviKit as a separately activated service. A MapKit API key must be activated for NaviKit by Yandex. Request activation from `paid-api-maps@yandex-team.ru`.

The Driver currently has the NaviKit Flutter dependency and Android style libraries configured, but the in-app voice-guidance interface and lifecycle are not integrated in this cutover. Until NaviKit activation and implementation are complete, the driver opens the external Yandex Navigator app.

## Verification gates

1. Add the GitHub MapKit key and run Passenger/Driver Android builds.
2. Add Geocoder and Router secrets to Supabase Edge Functions.
3. Review the live STAFF GO `route_provider` constraint before deploying `staff-go-quote` (the application code now records `yandex`).
4. Deploy Edge Functions only after key/licensing approval.
5. Test Batumi GPS, geocoding in Georgian/Russian/English, route legs with stops, route distance/ETA, fare snapshot, Driver navigation handoff and background GPS on physical Android devices.
6. Check APK size and cold-start performance; the native map SDK means the previous 6 MB APK target cannot be assumed.

## Current deployment status

Source changes are branch-only. No Edge Function has been deployed, no Supabase production secret or SQL data has been changed, and no final Passenger/Driver APK has been produced from this Yandex branch.
