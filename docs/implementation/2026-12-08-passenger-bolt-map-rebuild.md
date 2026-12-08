# MoonrideGo Passenger — Bolt-like UX rebuild and black Mapbox diagnosis

Date: 2026-12-08
Branch: `feature/passenger-bolt-map-rebuild-dec08`
Scope: Passenger Android app first; preserve backend, tariff, authentication, Supabase data, and existing ride lifecycle.

## Physical-device finding
Samsung Galaxy A07 screenshot shows the map canvas entirely black while the GPS blue-dot indicator is visible. This is a runtime/device failure; a successful Flutter analyze/test/APK build does not prove map style tiles rendered.

## Source audit (branch build/samsung-galaxy-a07-arm64)
- Shared renderer: `packages/moonride_maps/lib/moonride_mapbox_map.dart`.
- Renderer uses `mapbox_maps_flutter ^3.36.0`, `MapboxStyles.DARK`, and only creates `MapWidget` if `center ?? pickup` is non-null.
- Map token is read from `String.fromEnvironment('MAPBOX_PUBLIC_TOKEN')`; initializer sets MapboxOptions only if non-empty.
- Passenger workflow verifies that GitHub Actions secret `MAPBOX_PUBLIC_TOKEN` exists, then injects it using `--dart-define`. The check confirms presence only, not token validity/scopes, map style load, network reachability, or tile rendering.
- Passenger home calls the shared Mapbox widget with GPS position/pickup; map center may remain null until location is obtained. The black screenshot alone cannot determine whether map widget is absent or style loading failed; need runtime logs/style-loaded callback.
- Existing Bolt-like product docs describe full-screen map, bottom draggable booking sheet, pickup/destination, optional stops, verified quote and six MOONRIDE categories. The current device screenshot does not meet that quality bar.
- Prior docs mention Mapbox vehicle-app licensing gate. Before real ride/vehicle usage and production, confirm the applicable Mapbox license in writing; do not treat token setup as license approval.

## Rebuild design (original MOONRIDE brand, familiar ride-hailing pattern—not pixel-copy)
1. Full-bleed map behind UI, with explicit map load/error/retry states (not a silent black canvas).
2. Compact top overlay: MOONRIDE brand, pickup field (“ჩემი მდებარეობა”), destination field (“სად წავიდეთ?”), location recenter and SOS/112.
3. Draggable bottom sheet with three stable snap points: compact search, route/fare selection, booking review. Respect Galaxy A07 safe areas and avoid overlap with system bars.
4. Destination search -> pickup/dropoff and optional stops -> server-verified route quote (km/min/fare expiry) -> six enabled tariff categories -> payment option -> request ride.
5. Bottom nav HOME / ORDERS / PROFILE. SOS and safety UI becomes primary only during active ride.
6. Dark/navy surfaces with Moonride blue/yellow accents, accessible contrast, concise Georgian strings, adaptive sizing. Remove decorative clutter and unsupported “coming soon” tiles from home.
7. Keep auth, profile, quote/dispatch RPCs, tariffs and Supabase schema intact. No database mutation or provider secret in client.

## Map black-screen investigation and acceptance
- Add diagnostics for token-present (boolean only), map-created, style-loaded, style-load error, and map render readiness; never print token.
- Verify public token is the intended client token and has required Mapbox public scopes (styles/tiles/fonts read). Verify token restrictions/URL restrictions are compatible with Android SDK and the selected style. Validate access against the style endpoint without exposing token.
- Verify Android internet permission, SDK initialization order, dependency/version and style URI. Do not add fallback provider; Mapbox-only requirement stays.
- Add graceful retry and clear Georgian user-facing failure state if Mapbox style fails; retain pickup/destination controls and do not show a fake map.
- On device, record Android logcat Mapbox errors and verify map style-loaded + visible streets at Batumi coordinates and a second city.
- Map acceptance: map styles/tile layers visible; GPS recenter works; map tap coordinates work; route line renders; route fit camera does not hide map behind bottom sheet; test on Galaxy A07.

## Implementation phases
A. Baseline and regression guard: inspect current Passenger home state transitions, location lifecycle, quote, ride, navigation and widgets; preserve existing Supabase functions.
B. Fix map lifecycle first: token/style diagnostics, load/retry/error states, valid camera bootstrap, safe location acquisition, render annotations after style ready.
C. Recompose Passenger home: map-first canvas, top search controls, responsive draggable booking sheet, quote/category cards, nav and active-ride states.
D. Auth and API UX: preserve login/register; show safe, actionable validation/errors, do not mask auth gateway failures.
E. Automated tests: widget tests for no-GPS/map-loading/map-error/route/fare/active ride; analyze and tests; APK workflow.
F. Device acceptance: install the exact generated APK on Samsung Galaxy A07; verify map rendering and auth separately; only report functions as verified when observed.

## Release gates
- Flutter analyze and tests pass.
- APK built from this branch/commit and artifact metadata matches.
- Mapbox style loads on a physical Galaxy A07; black screen eliminated.
- Login/registration tested against Supabase with fresh Auth logs; no claims based solely on compilation.
- Ride request only tested with approved test driver/vehicle and server confirmation.
- No Supabase schema/data deletion, production deploy, or secret disclosure in this UI-only rebuild.
