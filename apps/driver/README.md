# MDriver

Flutter Android driver application using the shared Classic Blue theme, Supabase role validation and Mapbox.

## Connected features

- Supabase sign-in and active driver-role checks.
- Driver application and vehicle submission, document upload and admin review.
- Online/offline presence with GPS updates through the server-side presence RPC.
- Incoming ride offers with accept/reject.
- Ride lifecycle updates and active trip status.
- STAFF GO driver workflow.
- Shared MOONRIDE AI assistant screen; OpenAI API key remains server-side in Supabase.

## Mapbox

- Shared Mapbox Maps SDK through `packages/moonride_maps`.
- Mapbox-only map and route display; no TomTom, Yandex or 2GIS runtime fallback.
- Turn-by-turn voice navigation using the Mapbox Navigation SDK is a separate milestone and is not claimed as complete.

## Remaining release tests

- Real-device background GPS while locked, in Doze, after process restart and after network loss.
- Push notification delivery and ride-offer reliability.
- Complete Android sign-in, vehicle approval and ride acceptance flow.
- Driver earnings and payout lifecycle verification.
- AI chat requires the Supabase Edge Function secret `OPENAI_API_KEY`.
