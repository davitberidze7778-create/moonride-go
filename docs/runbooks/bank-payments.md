# MOONRIDE GO — Bank Payment Integration Runbook

This runbook describes the current staged implementation. Card payments remain unavailable until the additive migrations are applied, the Edge Function is deployed, merchant onboarding is complete, and sandbox/live verification passes.

## Current implementation

- Passenger creates a ride with `tbc_card` or `bog_card`.
- Card rides are created in `requested` + `payment_status=pending`; no driver offers are sent yet.
- The server creates a bank checkout order and returns only the hosted HTTPS checkout URL.
- The app opens the bank-hosted checkout and can request a server-side status refresh.
- BOG callbacks are verified using the bank's published RSA callback public key and the payment is then re-read from the BOG Payment Manager API.
- TBC callbacks are treated only as a notification; the server re-reads the payment using TBC's Get Payment Details API.
- Amount, currency, merchant reference, provider and ride are checked before marking paid.
- Only after successful verification does the server release the ride to dispatch.
- Admin receives a read-only finance dashboard. Driver sees whether a card-paid ride is confirmed. Passenger can resume/verify pending checkout from Orders.
- Gross card collections are posted to a balanced clearing/unallocated journal. Driver/platform split is deliberately not guessed until the approved commission and settlement policy is defined.

## Required Supabase Edge Function secrets

Set these in Supabase Dashboard → Edge Functions → Secrets. Do not place them in Flutter, GitHub source, chat, or app build arguments.

| Secret | Purpose |
|---|---|
| `BOG_CLIENT_ID` | BOG Payment Manager merchant client ID |
| `BOG_CLIENT_SECRET` | BOG Payment Manager merchant client secret |
| `TBC_CLIENT_ID` | TBC E-Commerce merchant client ID |
| `TBC_CLIENT_SECRET` | TBC E-Commerce merchant client secret |
| `TBC_API_KEY` | TBC Developers Portal API key |
| `MOONRIDE_PAYMENT_RETURN_URL` | Optional HTTPS return URL; if omitted, the built-in Supabase return page is used |

The Edge Function also uses the standard Supabase environment values `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY`, supplied by Supabase.

Optional provider method configuration:
- `BOG_PAYMENT_METHODS=card` by default. Add `bog_p2p` only if BOG activates that method for the Merchant; this is a BOG Internet/Mobile Bank checkout method.
- `TBC_PAYMENT_METHODS=5` by default (card). Add method `7` only if TBC activates Internet Bank for the Merchant; this is a bank-login checkout method, not an arbitrary account-to-account transfer.
- These hosted bank methods let a passenger authorize payment from their own bank account. They are distinct from manually transferring money to a personal IBAN, which requires separate bank approval and statement reconciliation.

## Callback URLs to register with the banks

Use the exact deployed Supabase project URL:

- BOG: `https://<project-ref>.supabase.co/functions/v1/moonride-payments?provider=bog`
- TBC: `https://<project-ref>.supabase.co/functions/v1/moonride-payments?provider=tbc`

TBC requires the callback URL to be registered in the E-Commerce Merchant Dashboard as well as supplied in the create-payment request. BOG callback signature validation is performed against the raw request body before parsing.

The Passenger return page is:
`https://<project-ref>.supabase.co/functions/v1/moonride-payments?return=1`

The Android Passenger build registers `ge.moonride.passenger://payment-return` so the bank's hosted checkout can return the user to the app. The user then presses “გადახდის შემოწმება”; the app never treats the browser redirect as proof of payment.

## BOG integration

Production API:
- OAuth token: `https://oauth2.bog.ge/auth/realms/bog/protocol/openid-connect/token`
- Create order: `https://api.bog.ge/payments/v1/ecommerce/orders`
- Payment details: `https://api.bog.ge/payments/v1/receipt/{order_id}`

The implementation uses HTTPS, OAuth client credentials, an idempotency key, the bank-hosted redirect URL, callback signature verification, and a follow-up server-to-server receipt lookup. Visa/Mastercard acceptance is through BOG acquiring. `bog_p2p` is optional and only enabled if the merchant has it activated.

## TBC integration

Production API:
- Access token: `https://api.tbcbank.ge/v1/tpay/access-token`
- Create payment: `https://api.tbcbank.ge/v1/tpay/payments`
- Payment details: `https://api.tbcbank.ge/v1/tpay/payments/{payId}`

The implementation uses the TBC developer API key and merchant client credentials, requests the hosted approval URL, and verifies the final status, amount and currency with Get Payment Details. Card method ID 5 is the default. Internet Bank method ID 7 must be activated by TBC before being added.

## Rollout checklist

1. Review the migration files in this branch and take a verified database backup.
2. Apply `20261201090000_centralized_payment_ledger.sql`.
3. Apply `20261201091000_card_payment_pre_dispatch_flow.sql`.
4. Deploy `moonride-payments` with the checked-in `supabase/config.toml` (`verify_jwt=false` is required for bank callbacks; the function performs user JWT validation itself for app actions).
5. Add merchant secrets and register the exact callback URLs with BOG/TBC.
6. Confirm bank sandbox credentials and use sandbox/test environment first.
7. Test: successful payment, failed payment, expired checkout, duplicate callback, invalid BOG signature, wrong amount, wrong currency, wrong order reference, user attempting another passenger's payment, cancellation while pending, and retry after expiry.
8. Verify the passenger ride remains undispatched until payment is bank-verified.
9. Verify the Admin journal balances and the bank settlement statement.
10. Only then set `payment.bog` / `payment.tbc` to available and enabled through a controlled Master Admin release.

## Not yet enabled / requires separate approval

- Automatic BOG/TBC driver payouts.
- Personal-account transfer collection and automated statement matching. A personal account must not be used for commercial collection unless the bank explicitly approves the arrangement and provides an appropriate reconciliation method. No bank login credentials are collected.
- Platform commission percentage and driver settlement split. No percentage has been invented; gross funds are currently recorded as unallocated clearing.
- Refund initiation UI and provider refund execution. Refund tables are prepared, but the end-to-end refund workflow still needs implementation and bank testing.
- Live payments. No bank credentials or live merchant activation have been supplied or verified.

## Safety rules

- Never store card PAN, CVV, PIN, bank passwords, or full card credentials.
- Never trust a browser redirect as payment confirmation.
- Never let a driver or passenger directly update payment status.
- Never release a card-funded ride to drivers before bank verification.
- Never enable the production feature flag while credentials, callback registration, tests, and settlement reconciliation are incomplete.
