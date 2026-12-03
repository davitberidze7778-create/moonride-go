# MOONRIDE

Classic Blue Flutter Android global Master Admin app named MOONRIDE. The scoped city/region/country Operations Admin is a separate app under `apps/operations_admin`. Access is restricted by the shared role gate to active `master_admin` profiles.

## Currently connected
- Dashboard reads passenger, driver, vehicle, ride and online-driver data.
- Passenger search/filter and account status changes through `go_admin_set_account_status`.
- Driver review through `go_admin_review_driver`.
- Vehicle approval with a selectable permitted category through `go_admin_review_vehicle`.
- Recent real rides and admin cancellation through `go_update_ride_status`.
- Online-driver coordinate list through `go_get_online_driver_map`.
- Feature switches backed by `go_app_feature_flags`.
- Active tariff plan and category-rate visibility.
- Scoped Operations Admin management: promote an existing separate active account, assign country/region/city scope and read permissions, list memberships, and revoke access. These actions use Master Admin-only RPCs and write membership audit records.

## Not yet production-complete
Tariff editing, document signed-preview/review, country/city/zone editing, comprehensive audit-log views, finance reconciliation, card PSP, Wallet ledger, refunds, payouts, vouchers, loyalty and support tickets remain outstanding or require backend support. Scoped Operations Admin currently has read-only access; its operational write actions remain disabled until each permission has a dedicated backend RPC and negative scope tests. No false revenue or payment values are displayed.
