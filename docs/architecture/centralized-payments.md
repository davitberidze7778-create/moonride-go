# MOONRIDE GO — Centralized Payments Architecture

Status: design baseline / implementation gated on bank onboarding and credential provisioning.
Scope: Passenger, Driver, Admin, public website, and Supabase-backed ride operations.

## Goals

- One authoritative payment lifecycle for all three apps.
- Direct server-to-server integrations with Bank of Georgia (BOG) and TBC.
- Visa and Mastercard acceptance through the acquiring bank; never integrate card-network rails directly.
- Cash, bank transfer, and MOONRIDE Wallet remain distinct tender types.
- Central ledger for passenger charges, platform commission, driver earnings, refunds, and payouts.
- Preserve existing rides, tariffs, wallets, voucher redemptions, loyalty rewards, and payout records.
- Plug and Pay may serve the WordPress website only; it is not the mobile-app payment authority.

## Existing production foundation (verified by read-only audit)

- `public.go_payment_attempts`: ride-linked attempts, provider constrained to `tbc` / `bog`, idempotency key, provider payment ID, checkout URL, provider response, and basic statuses.
- `public.go_wallet_accounts` and `public.go_wallet_transactions`: passenger wallet balance and transaction history.
- `public.go_driver_wallet_accounts` and `public.go_driver_wallet_transactions`: driver balance and transaction history.
- `public.go_driver_payout_requests` and private payout details: payout request workflow and bank account details.
- Existing RLS read policies restrict payment/wallet/payout reads to the owner and Master Admin.
- Existing finance migration explicitly left card PSP feature flags unavailable until provider credentials and webhook verification exist.
- Current payment attempt provider/status constraints are too narrow for full lifecycle, refunds, reconciliation, and future providers. Do not alter production constraints until an additive migration is reviewed and tested.

## Target topology

Flutter Passenger / Driver / Admin
        |
        | authenticated HTTPS requests; no bank secrets in apps
        v
Supabase Edge Functions (payment orchestration boundary)
        |-- create-payment (passenger-owned ride, server-calculated amount)
        |-- payment-return (user-facing status refresh only; never authoritative)
        |-- bank-webhook-bog (signature/authentication + event deduplication)
        |-- bank-webhook-tbc (signature/authentication + event deduplication)
        |-- verify-payment (server-to-server bank status confirmation)
        |-- request-refund (permission-checked, linked to original capture)
        |-- reconcile-bank-transfers (statement/import/API reconciliation)
        |
        v
Postgres: payment intents + provider transactions + webhook inbox + immutable ledger
        |
        +--> BOG Payment Manager / BOG approved acquiring APIs
        +--> TBC E-Commerce / Checkout API
        +--> bank-approved payout/statement services

The browser/app redirect is only a UX signal. A ride is marked paid only after the server verifies final status with the bank and validates merchant, amount, currency, order reference, and provider payment ID.

## Payment lifecycle

created -> pending -> authorized -> succeeded
                     |          |
                     |          +-> refund_pending -> refunded / partially_refunded
                     +-> failed / cancelled / expired

Disputes and reversals are recorded as separate events; historical transactions are never overwritten or deleted.

## Required data model (additive)

1. `go_payment_intents`
   - ride_id, passenger_id, amount_minor, currency_code, tender_type, provider, status
   - immutable server-calculated fare snapshot, expires_at, idempotency_key
2. `go_payment_provider_transactions`
   - intent_id, provider_payment_id, provider_reference, amount_minor, currency_code
   - status, verified_at, sanitized provider metadata, timestamps
3. `go_payment_webhook_events`
   - provider, provider_event_id (unique), received_at, signature_verified, processing_status
   - minimal sanitized payload / payload hash; no cardholder data
4. `go_payment_refunds`
   - original transaction, amount_minor, reason, requested_by, provider_refund_id, status
5. `go_bank_transfer_matches`
   - bank, account alias, statement transaction reference, transfer reference, amount, currency
   - matching status and reviewer/audit metadata
6. `go_financial_ledger_entries`
   - append-only double-entry entries for passenger collection, platform fee, driver payable,
     refunds, chargebacks, wallet movement, and payout settlement.
7. `go_payment_audit_events`
   - actor, action, object reference, timestamp, correlation ID.

Use integer minor units for payment calculations where provider APIs expect minor units; preserve the authoritative tariff precision and explicitly round only at the payment boundary. Never store PAN, CVV, PIN, bank passwords, or full card data. Use bank-hosted checkout/tokenization.

## Settlement and commission

- A successful customer payment creates balanced ledger entries: bank clearing / customer collection,
  platform commission payable, and driver payable, based on the approved commission rule.
- Driver payout is a separate, approved settlement process; do not treat wallet balance as proof
  that a bank transfer was made.
- Cash rides are recorded separately and included in driver/platform reconciliation.
- No split tender unless product rules are explicitly changed.
- Existing wallet rules, voucher use, 10th-ride loyalty discount, and cancellation refund behavior
  must remain intact and be covered by regression tests.

## Security controls

- Bank credentials are server-side secrets only; never expose them in Flutter, web bundles, logs, or database rows.
- Verify webhook authentication/signature according to each bank's current specification.
- Deduplicate webhook events and payment creation with unique constraints and idempotency keys.
- Lock the payment intent/ride during state transitions; reject amount/currency/order mismatches.
- Re-query the bank API for final status after callback; never trust redirect parameters.
- Restrict refunds and payouts by role, scope, amount limits, and dual-control policy where required.
- Keep provider responses sanitized; redact access tokens, PAN, account credentials, and personal data.
- RLS for user-visible reads; privileged mutations only through server functions / narrow RPCs.
- Add monitoring for callback failures, duplicate events, mismatched amounts, stale pending payments,
  reconciliation drift, and payout failures.

## Bank onboarding prerequisites

- BOG: merchant/acquiring onboarding and Payment Manager credentials; confirm production API access,
  callback registration, refund scope, settlement account, and any statement/transfer API permissions.
- TBC: E-Commerce merchant onboarding, client credentials/API key, production activation,
  callback configuration, payment method activation, refund scope, and settlement account.
- Visa/Mastercard are accepted via the selected acquiring bank; no direct Mastercard network API.
- Personal-account transfers are not equivalent to merchant acquiring. Enable them only if the bank
  explicitly permits the intended commercial use and provides an approved reconciliation route.
  Never collect bank login credentials. Prefer a merchant settlement account for production ride revenue.

## Rollout gates

1. Read-only schema/code audit and backup/restore readiness.
2. Additive schema + RLS + immutable ledger + automated tests in an isolated environment.
3. Provider adapter implementation with mocked bank APIs and signed-webhook test fixtures.
4. Bank sandbox certification for BOG and TBC.
5. Production credentials configured by the account owner; never request secrets in chat.
6. Controlled low-value live transaction, refund, duplicate-callback, and reconciliation tests.
7. Enable card payments per country/provider only after all gates pass.
8. Gradual production rollout with kill switch and cash fallback.

## Explicit non-goals for the first release

- No storing or processing raw card numbers/CVV.
- No direct Mastercard network integration.
- No unverified personal-bank-account collection.
- No production DB mutation or payment feature-flag activation before tests and bank credentials.
- No deletion or destructive rewrite of existing finance tables.
