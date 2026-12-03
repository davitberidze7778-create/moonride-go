# MoonrideGo — Passenger Android

Flutter passenger app using Supabase GO services and the shared Mapbox Maps SDK. Mapbox server-side search and route code is prepared in this branch but has not yet been deployed to live Supabase.

## Implemented in the passenger branch

- Supabase email/password registration and sign-in, plus passenger-role validation.
- Phone-number sign-in and registration through SMS OTP; phone signup writes the passenger name and verified number to the own profile after OTP verification.
- Active-ride driver tracking uses a passenger-owned RPC that returns only the assigned driver's fresh GPS location; the app polls every 10 seconds and shows the driver marker on the Mapbox map and active-order card.
- Google sign-in and email password recovery.
- GPS permission request on first app screen and current-position capture.
- Mapbox Orbis raster map tiles; no 2GIS SDK dependency or 2GIS key.
- Tap the map to set pickup or destination; Mapbox reverse geocoding resolves the selected point to an address.
- Mapbox place search and up to four intermediate stops.
- Automatic fastest-route quote after selecting a destination when GPS and city service are ready.
- Route line, distance in kilometres, estimated minutes, and prices for passenger categories.
- Passenger fare list excludes MINIVAN and GROUP RIDE; ECONOM, ECONOM+, COMFORT, COMFORT+, XL, and PREMIUM remain.
- Tariff selection opens the payment-method sheet.
- Profile fields for full name, phone, and email, with name/phone saved to the signed-in passenger profile.
- Orders tab reads actual `go_rides`, rather than displaying fare quotes as completed bookings.
- Route direction reversal and 112 emergency-call shortcut.

## Phone authentication setup

Phone OTP requires Phone provider enabled in Supabase Auth and a configured SMS provider (for example Twilio, Vonage, or MessageBird). The Flutter flow is implemented, but it cannot be considered operational until a real SMS provider is configured and a real Georgian phone number completes send + verify on-device. Do not test by sending repeated OTPs to arbitrary numbers; Supabase rate limits and SMS charges may apply.

## Mapbox key setup

The mobile map reads `MAPBOX_PUBLIC_TOKEN` from a Dart define. The GitHub Actions workflow passes the repository secret with that name into the APK build.

The authenticated `quote-route` Supabase Edge Function uses a separate `MAPBOX_ACCESS_TOKEN` Supabase Edge Function secret. The GitHub public token and Supabase server token are separate settings. The Edge Function must have the server key to calculate server-verified route legs.

Mapbox Maps SDK uses the dark vector style and includes the required Mapbox attribution. The map shows Mapbox / OpenStreetMap attribution.

## Booking and payments — blocked pending backend readiness

The app opens the payment-choice sheet after a fare category is selected and reads current feature-flag / driver-availability information from `quote-route`.

The present Supabase project is not ready to dispatch real rides or accept payments:
- `ride.booking_dispatch` and `payment.cash` are disabled and unavailable.
- TBC, Bank of Georgia, and Wallet payment flags are disabled and unavailable.
- There is no Wallet ledger or Wallet RPC implementation.
- No approved vehicle is registered, no approved driver has a work city, and no fresh online driver GPS location is available.

For safety, payment options remain disabled and no fake booking success is shown. The current `go_create_ride_from_quote` server function still supports cash only; card and Wallet payments need their provider / ledger integrations before they can be enabled. Do not turn on dispatch until a real approved driver, vehicle, city assignment, and fresh online location exist.

## Build

GitHub Actions workflow: `.github/workflows/passenger-android-apk.yml`

The workflow runs `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build apk --release`, then uploads the APK as the `moonride-passenger-apk` artifact. A successful source update is not proof of a successful APK build; use the latest workflow run and its artifact as the build verification.
