# MOONRIDE GO — Bolt-inspired passenger design system

Date: 2026-12-08
Status: implementation in progress
Branch: `feature/passenger-bolt-map-rebuild-dec08`

This is an original MOONRIDE design using familiar ride-hailing interaction patterns. It does not reproduce Bolt's logo, trademarks, or proprietary artwork.

## Product design decision

- Keep MOONRIDE identity, M + location-pin logo, Classic Blue brand and all MOONRIDE fare categories.
- Adopt a map-first ride-booking flow with the map as the dominant screen area.
- Use a light, road-readable Mapbox map with clear street labels and branded route/vehicle annotations.
- Use a clean light bottom sheet and compact white header cards over the map; use deep navy as the primary action color and MOONRIDE gold as a restrained accent.
- Use HOME / ORDERS / PROFILE only for passenger bottom navigation.
- Show SOS as a safety action in the active-ride state, not as a distracting home-screen primary action.

## Passenger home composition

1. Full-bleed Mapbox map, with pickup and destination markers and route geometry supplied by the quote service.
2. Floating brand header with MOONRIDE logo, greeting and location recenter action.
3. One route-entry card containing pickup and destination fields.
4. Map-tap selection state with a visible prompt.
5. Horizontal frequently-used destinations (Batumi launch market only; make favorites/city-aware in a future country/city pass).
6. Optional stops and scheduled ride controls.
7. Server-returned distance, ETA and quote options only; no client-invented price or availability.
8. Six permitted MOONRIDE categories; category selection continues through the existing secure quote/payment flow.
9. White bottom navigation with accessible labels and HOME / ORDERS / PROFILE.

## Responsive behavior

- Support compact Android devices such as Samsung Galaxy A07.
- Sheet initial position: 47% for destination entry and 72% when verified fare options exist; draggable range 29–90%.
- Input targets and buttons should remain comfortably tappable, and sheet content scrolls independently of the map.
- Map recenter button remains above the sheet at its initial snap state.
- Safe areas are respected around the floating header and bottom system/navigation region.

## Mapbox behavior

- Passenger map defaults to the user's GPS coordinates when available; before GPS resolves, show the Batumi launch-city camera (41.6168, 41.6367) so the map can still initialize. This is not a global default for other countries.
- Use Mapbox Standard with the day light preset and 3D buildings disabled for a clear road-map appearance. Evaluate a MOONRIDE Studio style after the map successfully loads on device.
- Capture map-created, style-loaded, map-loaded and load-error events without logging access tokens.
- Show a retry state rather than leaving a silent black canvas; watchdog reports a failure when no successful style load arrives within 18 seconds.
- Re-render custom annotations after style load.
- Keep Mapbox attribution/wordmark visible and legible.
- Physical-device verification is mandatory; a successful APK build alone does not confirm map rendering.

## Functional boundaries

- Preserve Supabase authentication, profile, ride stream, quote-route, fare selection, payment flow, dispatch, cancellation, wallet and loyalty behavior.
- Do not alter schema, delete data, change secrets, or weaken server authorization as part of UI work.
- Manual pickup selection can be used for route quotes when a service city has already been resolved.
- Map search and reverse geocoding remain Mapbox-backed via the existing quote service; no Yandex, TomTom or 2GIS fallback is introduced.
- Driver/Admin visual redesign is a separate pass after the passenger home and map are accepted.

## Acceptance gates

- [ ] Flutter analyze and passenger tests pass on the exact branch commit.
- [ ] APK created from the latest branch head.
- [ ] Mapbox Standard day map, street labels and tiles visibly load on Galaxy A07.
- [ ] GPS recenter, pickup selection, destination search and reverse-geocoded map selection work.
- [ ] Verified route geometry and fare quote display without clipping or obscuring the map.
- [ ] All six active fare categories remain correct and no disallowed categories appear.
- [ ] Bottom navigation remains HOME / ORDERS / PROFILE and labels are legible.
- [ ] Sign-in and registration work against the live Supabase project; test Auth independently from the map.
- [ ] One complete ride is tested with an approved test driver/vehicle before making a production-readiness claim.
- [ ] Confirm Mapbox licensing applicable to the passenger/driver mobility use case before production rollout.
