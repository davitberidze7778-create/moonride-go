# MDriver

Classic Blue Flutter Android driver app named MDriver. Uses the shared `moonride_core` package and the authenticated `driver` profile role.

## Currently connected
- Supabase phone OTP sign-in and new-driver registration, email/password sign-in, Google account registration, and role/suspended-account checks. New accounts are assigned only the `driver` role; vehicle and driver application approval remains controlled by Master Admin.
- Driver application submission via `go_submit_driver_application`.
- Vehicle application submission via `go_submit_vehicle_application`.
- Approved-driver plus approved-vehicle gate before online mode.
- GPS permission, current fix and foreground location updates through `go_update_driver_presence`.
- Incoming `sent` offers and accept/reject through `go_respond_driver_offer`.
- Active ride lifecycle through `go_update_ride_status`.
- Vehicle, driver and document-status views from existing GO tables.

## Not yet production-complete
Document file upload UX, background-safe location service, in-app Mapbox turn-by-turn voice navigation, SOS, driver earnings/payouts, wallet, and real-device lifecycle testing remain outstanding. The app does not fake a successful ride or payout. Phone OTP and Google registration are implemented in the current source. SMS delivery and end-to-end account approval require real-device acceptance testing.
