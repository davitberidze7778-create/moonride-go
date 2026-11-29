# Scoped Operations Admin — Backend Authorization Design

## Why this is a separate build item

The current `profiles.role` CHECK constraint allows only `passenger`, `driver`, and `master_admin`. Current administrative RLS policies and privileged RPCs use `is_master_admin()` directly. The existing Android `apps/admin` app is therefore a Master Admin console, not a scoped city-admin product.

Do not make `is_master_admin()` return true for ordinary admins. That would silently grant global access to passenger PII, driver locations, finances, tariffs, payouts and all cities.

## Target role model

- `passenger`: can access only their own profile, quotes, rides, wallet and support data.
- `driver`: can access only their own driver application, vehicles, offers, assigned rides, presence and driver ledger.
- `admin`: receives one or more explicit active scope memberships plus a permission set. Scope can be country, region or city. No implicit global access.
- `master_admin`: global authority across all countries, regions and cities; can create/revoke scoped administrators and configure global policies.

Support, fleet, finance and customer-care staff should initially be permission bundles attached to an `admin` membership, not additional top-level profile roles. This avoids role proliferation while preserving least privilege.

## Proposed membership record

A new private/admin schema membership table should record:

- user_id (references profiles.id)
- scope_type: country | region | city
- country_id / region_id / city_id (exactly the scope key required by scope_type)
- permissions: allow-listed text array, never arbitrary client-supplied actions
- is_active, valid_from, valid_until
- created_by, created_at, updated_at, revoked_by, revoked_at, reason

Constraints must ensure exactly one valid scope target is set and that the selected region/city belongs to its parent. A user may hold multiple non-overlapping memberships when explicitly granted.

## Permission vocabulary

Initial permissions to implement and test:

- dashboard.read
- passengers.read / passengers.manage_status
- drivers.read / drivers.review
- vehicles.read / vehicles.review
- rides.read / rides.cancel / rides.reassign
- dispatch.read / dispatch.manage
- tariffs.read / tariffs.manage
- zones.read / zones.manage
- support.read / support.manage
- incidents.read / incidents.manage
- finance.read
- payouts.read / payouts.review
- vouchers.read / vouchers.manage
- feature_flags.read / feature_flags.manage

Master-only permissions:

- admins.manage
- roles.manage
- countries.manage
- global_settings.manage
- payment_providers.manage
- wallet.credit
- finance.reconcile
- security.audit
- global_feature_flags.manage

Do not give all permissions to a new admin by default. Membership creation must select the scope and explicit permissions.

## Authorization implementation requirements

1. Keep `is_master_admin()` strictly global and unchanged in meaning.
2. Add private, narrowly scoped helper functions such as `has_admin_permission(permission, city_id)` and `can_admin_country/region/city(...)`. They must derive the actor from `auth.uid()`; never accept actor user_id from the client.
3. Helpers must verify an active profile, active membership, valid time window, requested permission, and parent-child scope relationship.
4. Keep privileged helper functions out of exposed schemas where possible. If SECURITY DEFINER is required, pin `search_path`, validate `auth.uid()`, revoke default PUBLIC execution, and grant only required roles.
5. Do not use user-editable `user_metadata` or JWT claims as the source of authorization. The database membership is authoritative.
6. Update every affected SECURITY DEFINER RPC. A UI hide/show check is not authorization.
7. Update RLS policies per data ownership and scope. Do not replace all occurrences of `is_master_admin()` with a broader helper.
8. Keep wallet credit, provider configuration, global tariff defaults, country management, role assignment, and global security actions Master Admin-only unless a separately reviewed permission is explicitly designed.
9. Write an audit event for each admin action, including actor, target, action, scope, reason, before/after values and timestamp.
10. Deny by default if a target record cannot be mapped to a city or permitted scope.

## Data-to-scope mapping

- `go_rides`: direct `city_id`.
- `driver_profiles`: `work_city_id`; residence city is not sufficient to grant operational authority.
- `vehicles`: derive scope from the owner's approved driver work city and verify ownership.
- `driver_live_locations`: derive scope from the driver's approved work city; expose only operational fields needed by the assigned admin.
- `go_tariff_plans`: use explicit city_id, region_id or country_id according to scope_type.
- `go_service_zones`: direct city_id.
- `profiles`: no city_id exists today. Scope access must be derived through relevant driver/ride relations or a dedicated, reviewed profile-to-service-city mapping. Never expose all profiles to a city admin.
- Global configuration, PSP secrets, country-wide finance and role tables remain Master Admin-only by default.

## Existing hard-coded Master Admin dependencies found

The read-only audit found RLS policies and SECURITY DEFINER RPCs that directly call `is_master_admin()`, including profile access, driver and vehicle review, online-driver map, ride visibility, feature flags, tariff plans, wallet data, vouchers, payouts, category assignments, regions, zones, and STAFF GO operations.

These dependencies must be classified one by one into:
- global Master Admin-only;
- scoped Operations Admin with an explicit permission and city/region/country filter;
- ordinary user-owned access.

No blanket policy rewrite is safe.

## Safe migration sequence

1. Re-audit all role constraints, profile triggers, RLS policies, storage policies, realtime policies, RPCs and edge functions that rely on `is_master_admin()`.
2. Create the membership schema and constraints without changing existing access.
3. Add and test scope helper functions in isolation.
4. Add `admin` to the role constraint only after profile-creation and role-protection triggers are updated.
5. Add scoped SELECT policies and read-only admin RPCs first.
6. Add scoped review/status/dispatch operations individually with audit logging.
7. Keep finance, wallet credits, PSP and global settings Master Admin-only.
8. Add a separate Operations Admin app after backend permission contracts are stable.
9. Run positive and negative SQL tests for every scope and permission.
10. Only then create the first scoped admin membership and perform a real-device test.

## Mandatory negative tests

- City A admin cannot read City B ride, driver, vehicle, live location, tariff or incident data.
- City admin cannot access a profile with no permitted relationship to their city.
- Read-only admin cannot call manage/review/cancel RPCs.
- Driver reviewer cannot edit tariffs or issue wallet credits.
- Finance viewer cannot suspend accounts or view driver GPS.
- Expired/revoked membership loses access immediately on the next request.
- Suspended admin profile is denied even if a membership row remains active.
- Admin cannot add permissions, change their own scope, create another admin or promote themselves.
- Master Admin retains global access.
- Passenger and driver access remains limited to their own authorized data.

## Current decision

This is a design/audit artifact only. No production schema, policy, function, profile role or data has been changed by this document.
