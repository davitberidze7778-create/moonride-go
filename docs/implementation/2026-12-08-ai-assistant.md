# MOONRIDE in-app AI assistant

## What is included

- Authenticated Supabase Edge Function: `moonride-ai-assistant`.
- OpenAI Responses API integration; no OpenAI key is shipped in a mobile app.
- Shared Flutter client helper: `packages/moonride_core/lib/moonride_ai_service.dart`.
- Supports passenger, driver, admin and master-admin profiles that are active.
- Accepts up to 12 recent messages, limits each message to 4,000 characters, and returns a short answer.
- Stateless OpenAI requests use `store: false`; the function does not persist chat transcripts.
- The assistant is informational only and cannot book, cancel, refund or dispatch rides.

## Supabase secrets required

Add these in Supabase Edge Function Secrets:

- `OPENAI_API_KEY`: OpenAI API key. Keep it server-side; never put it in GitHub source, Flutter defines, or a mobile build.
- `OPENAI_MODEL`: optional model override. The default in this function is `gpt-6.2-astra`.

The function also uses the standard Supabase Edge Function environment variables. Deploy with JWT verification enabled.

## Client usage

Call `MoonrideAiService().reply(messages: [...])` from an authenticated Flutter screen. Message objects contain only `role` (`user` or `assistant`) and `content`. Keep only the latest 12 messages in the request.

## Not yet complete

This commit adds the secure server endpoint and reusable Flutter client. It does not yet add a visible chat screen to Passenger, Driver or Admin. Deployment and a real request test remain blocked until `OPENAI_API_KEY` is added to Supabase Edge Function Secrets.
