# MOONRIDE Operations Admin

Scoped city/region/country operations console. This is a separate product surface from the global Master Admin app.

## Current implementation

- Email/password sign-in with the shared `admin` role gate.
- City list is returned only for active memberships with `dashboard.read`.
- Reads the scoped dashboard, rides, drivers, passengers, vehicles and live driver locations through dedicated Supabase RPCs.
- Permissions are derived from the administrator's active scope memberships.
- Read-only by design in this first phase. No approve, suspend, cancel, dispatch, tariff, finance or payment mutations are exposed yet.
- Uses the shared Classic Blue design system and TomTom tiles when the server build supplies `TOMTOM_API_KEY`; OpenStreetMap is the fallback if the TomTom key is not configured.

## Required backend state

The Supabase migrations `20261129202652_scoped_admin_memberships_and_permissions`, `20261129202803_scoped_admin_read_only_operations_apis`, `20261129202840_scoped_admin_city_selector_rpc`, and `20261129202909_scoped_admin_city_coordinates` must be present.

A Master Admin must promote a separate active account to `admin` and assign a city/region/country membership with `dashboard.read`. Other tabs appear only when their corresponding read permission is assigned.

## Release note

The UI must not be treated as operational until a real scoped admin account passes cross-city denial tests and the app is installed and exercised on a real Android device.
