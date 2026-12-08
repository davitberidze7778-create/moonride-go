# MOONRIDE GO — Passenger Android

Flutter passenger app connected to Supabase GO services and the shared Mapbox Maps SDK.

## Passenger capabilities

- Email/password registration and sign-in, passenger-role validation, password recovery, phone OTP flow and Android Google Sign-In.
- GPS pickup location, Mapbox map, Mapbox geocoding/reverse geocoding and Mapbox Directions route quotes.
- Pickup, destination and up to four intermediate stops.
- Route distance, estimated duration, fare quote and the six passenger categories: ECONOM, ECONOM+, COMFORT, COMFORT+, XL and PREMIUM.
- Fare quote snapshots, payment-method selection, actual GO ride history and active-ride driver location.
- Profile details, safety/support entry points and the in-app MOONRIDE AI assistant screen.
- Classic Blue visual identity and branded Android splash/icon.

## Mapbox setup

- Mobile map token: GitHub Actions secret `MAPBOX_PUBLIC_TOKEN`; it is passed to Flutter as `--dart-define=MAPBOX_PUBLIC_TOKEN`.
- Server-side search and routing token: Supabase Edge Function secret `MAPBOX_ACCESS_TOKEN`.
- Never place the server token in Flutter source, build arguments or a public GitHub secret.
- Mapbox is the only runtime map/search/routing provider. Yandex, TomTom and 2GIS must not be restored as fallbacks.
- Permanent Geocoding is used for pickup/dropoff coordinates that are stored with ride quotes. Confirm Mapbox storage rights and commercial vehicle-use licensing before production release.
- Full turn-by-turn voice navigation remains a separate Driver Navigation SDK milestone.

## Authentication requirements

- Phone OTP requires Supabase Phone provider and a configured SMS provider. The code path must be tested with a real Georgian number before production.
- Android Google Sign-In requires the Google Web OAuth client ID and Android package/SHA-1 configuration. The client ID is injected through GitHub Actions secret `GOOGLE_SERVER_CLIENT_ID`.
- Do not commit OAuth client secrets, service-role keys or any Mapbox secret token.

## In-app AI assistant

The shared chat screen calls the authenticated Supabase Edge Function `moonride-ai-assistant`. The OpenAI API key must be stored only as the Supabase Edge Function secret `OPENAI_API_KEY`; optional model override: `OPENAI_MODEL`. The function uses the OpenAI Responses API with `store: false` and does not persist chat transcripts. Until the secret is configured and the function is deployed, the chat screen will show a temporary-unavailable message.

## Payments and dispatch

Payment methods and ride dispatch remain controlled by Supabase feature flags and backend readiness. Do not enable TBC, Bank of Georgia, Wallet or live dispatch until the merchant credentials, signed webhooks, idempotency, refunds/reconciliation and approved driver/vehicle coverage have been tested end-to-end. The app must never display a successful booking or payment unless Supabase confirms it.

## Build and release

Workflow: `.github/workflows/passenger-android-apk.yml`.

Required GitHub Actions secrets:
- `MAPBOX_PUBLIC_TOKEN`
- `GOOGLE_SERVER_CLIENT_ID`

The workflow runs Flutter dependency resolution, static analysis, tests, Mapbox/Google credential presence checks, APK packaging and artifact upload. A source commit is not proof of a successful APK; check the workflow conclusion and uploaded artifact, then install and test on a physical Android device.
