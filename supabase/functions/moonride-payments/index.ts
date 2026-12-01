import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.57.0";

type AdminClient = SupabaseClient<any, "public", any>;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};
const respond = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: cors });
const json = (value: unknown) => value && typeof value === "object" ? value as Record<string, any> : {};
const amountMinor = (value: unknown) => Math.round(Number(value) * 100);
const env = (name: string) => Deno.env.get(name)?.trim() ?? "";
const safeBankError = "ბანკის გადახდის სერვისი დროებით მიუწვდომელია. თანხა არ ჩამოგეჭრა.";

type Provider = "bog" | "tbc";
type FinalStatus = "succeeded" | "failed" | "expired" | "refunded" | "partially_refunded" | "pending";

const BOG_PUBLIC_KEY = `-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAu4RUyAw3+CdkS3ZNILQh
zHI9Hemo+vKB9U2BSabppkKjzjjkf+0Sm76hSMiu/HFtYhqWOESryoCDJoqffY0Q
1VNt25aTxbj068QNUtnxQ7KQVLA+pG0smf+EBWlS1vBEAFbIas9d8c9b9sSEkTrr
TYQ90WIM8bGB6S/KLVoT1a7SnzabjoLc5Qf/SLDG5fu8dH8zckyeYKdRKSBJKvhx
tcBuHV4f7qsynQT+f2UYbESX/TLHwT5qFWZDHZ0YUOUIvb8n7JujVSGZO9/+ll/g
4ZIWhC1MlJgPObDwRkRd8NFOopgxMcMsDIZIoLbWKhHVq67hdbwpAq9K9WMmEhPn
PwIDAQAB
-----END PUBLIC KEY-----`;

function requiredReturnUrl(): string {
  const configured = env("MOONRIDE_PAYMENT_RETURN_URL");
  if (configured.startsWith("https://")) return configured;
  const base = env("SUPABASE_URL").replace(/\/$/, "");
  if (!base.startsWith("https://")) throw new Error("PAYMENT_RETURN_URL_NOT_CONFIGURED");
  return `${base}/functions/v1/moonride-payments?return=1`;
}
function callbackUrl(provider: Provider): string {
  const base = env("SUPABASE_URL").replace(/\/$/, "");
  if (!base.startsWith("https://")) throw new Error("SUPABASE_URL_NOT_CONFIGURED");
  return `${base}/functions/v1/moonride-payments?provider=${provider}`;
}
function parseIntList(value: string, fallback: number[]): number[] {
  const parsed = value.split(",").map(x => Number(x.trim())).filter(x => Number.isInteger(x) && x > 0);
  return parsed.length ? parsed : fallback;
}

async function bogToken(): Promise<string> {
  const id = env("BOG_CLIENT_ID"), secret = env("BOG_CLIENT_SECRET");
  if (!id || !secret) throw new Error("BOG_CREDENTIALS_NOT_CONFIGURED");
  const basic = btoa(`${id}:${secret}`);
  const response = await fetch("https://oauth2.bog.ge/auth/realms/bog/protocol/openid-connect/token", {
    method: "POST",
    headers: { Authorization: `Basic ${basic}`, "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "client_credentials" }),
  });
  const data = json(await response.json().catch(() => ({})));
  if (!response.ok || typeof data.access_token !== "string") throw new Error("BOG_AUTH_FAILED");
  return data.access_token;
}

async function tbcToken(): Promise<string> {
  const id = env("TBC_CLIENT_ID"), secret = env("TBC_CLIENT_SECRET"), apiKey = env("TBC_API_KEY");
  if (!id || !secret || !apiKey) throw new Error("TBC_CREDENTIALS_NOT_CONFIGURED");
  const form = new URLSearchParams({ client_id: id, client_secret: secret });
  const response = await fetch("https://api.tbcbank.ge/v1/tpay/access-token", {
    method: "POST",
    headers: { apikey: apiKey, "Content-Type": "application/x-www-form-urlencoded" },
    body: form,
  });
  const data = json(await response.json().catch(() => ({})));
  if (!response.ok || typeof data.access_token !== "string") throw new Error("TBC_AUTH_FAILED");
  return data.access_token;
}

async function createBogOrder(intent: Record<string, any>, ride: Record<string, any>) {
  const token = await bogToken();
  const amount = Number(intent.amount_minor) / 100;
  const body = {
    application_type: "mobile",
    callback_url: callbackUrl("bog"),
    external_order_id: intent.merchant_order_reference,
    capture: "automatic",
    ttl: 12,
    purchase_units: {
      currency: intent.currency_code,
      total_amount: amount,
      basket: [{
        product_id: `MOONRIDE-${ride.id}`,
        description: "MOONRIDE GO ride",
        quantity: 1,
        unit_price: amount,
      }],
    },
    redirect_urls: {
      success: requiredReturnUrl(),
      fail: requiredReturnUrl(),
    },
    payment_method: env("BOG_PAYMENT_METHODS").split(",").map(x => x.trim()).filter(Boolean).length
      ? env("BOG_PAYMENT_METHODS").split(",").map(x => x.trim()).filter(Boolean)
      : ["card"],
  };
  const response = await fetch("https://api.bog.ge/payments/v1/ecommerce/orders", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
      "Accept-Language": "ka",
      "Idempotency-Key": intent.id,
    },
    body: JSON.stringify(body),
  });
  const data = json(await response.json().catch(() => ({})));
  const checkoutUrl = data?._links?.redirect?.href;
  if (!response.ok || typeof data.id !== "string" || typeof checkoutUrl !== "string" ||
      !checkoutUrl.startsWith("https://")) throw new Error("BOG_ORDER_CREATE_FAILED");
  return { providerPaymentId: data.id, checkoutUrl, sanitized: { orderId: data.id } };
}

async function createTbcOrder(intent: Record<string, any>, ride: Record<string, any>) {
  const apiKey = env("TBC_API_KEY");
  const token = await tbcToken();
  const methods = parseIntList(env("TBC_PAYMENT_METHODS"), [5]);
  const body = {
    amount: { currency: intent.currency_code, total: Number(intent.amount_minor) / 100 },
    returnurl: requiredReturnUrl(),
    callbackUrl: callbackUrl("tbc"),
    expirationMinutes: 12,
    methods,
    preAuth: false,
    language: "KA",
    merchantPaymentId: intent.merchant_order_reference,
    description: "MOONRIDE GO ride",
  };
  const response = await fetch("https://api.tbcbank.ge/v1/tpay/payments", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      apikey: apiKey,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });
  const data = json(await response.json().catch(() => ({})));
  const links = Array.isArray(data.links) ? data.links : [];
  const checkoutUrl = links.find((x: any) => x?.rel === "approval_url")?.uri;
  if (!response.ok || typeof data.payId !== "string" || typeof checkoutUrl !== "string" ||
      !checkoutUrl.startsWith("https://")) throw new Error("TBC_ORDER_CREATE_FAILED");
  return { providerPaymentId: data.payId, checkoutUrl, sanitized: { payId: data.payId } };
}

function verifyBogCallbackSignature(rawBody: string, signature: string | null): Promise<boolean> {
  if (!signature) return Promise.resolve(false);
  return (async () => {
    try {
      const pem = BOG_PUBLIC_KEY.replace(/-----BEGIN PUBLIC KEY-----|-----END PUBLIC KEY-----|\s/g, "");
      const keyBytes = Uint8Array.from(atob(pem), c => c.charCodeAt(0));
      const key = await crypto.subtle.importKey(
        "spki", keyBytes, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"],
      );
      const sig = Uint8Array.from(atob(signature.trim()), c => c.charCodeAt(0));
      return await crypto.subtle.verify(
        "RSASSA-PKCS1-v1_5", key, sig, new TextEncoder().encode(rawBody),
      );
    } catch {
      return false;
    }
  })();
}

async function getBogDetails(orderId: string) {
  const token = await bogToken();
  const response = await fetch(`https://api.bog.ge/payments/v1/receipt/${encodeURIComponent(orderId)}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const data = json(await response.json().catch(() => ({})));
  if (!response.ok) throw new Error("BOG_STATUS_CHECK_FAILED");
  return data;
}

async function getTbcDetails(payId: string) {
  const token = await tbcToken();
  const response = await fetch(`https://api.tbcbank.ge/v1/tpay/payments/${encodeURIComponent(payId)}`, {
    headers: { Authorization: `Bearer ${token}`, apikey: env("TBC_API_KEY") },
  });
  const data = json(await response.json().catch(() => ({})));
  if (!response.ok) throw new Error("TBC_STATUS_CHECK_FAILED");
  return data;
}

function classifyStatus(provider: Provider, details: Record<string, any>): FinalStatus {
  if (provider === "bog") {
    const key = String(details.order_status?.key ?? "").toLowerCase();
    if (key === "completed") return "succeeded";
    if (key === "rejected") return "failed";
    if (key === "refunded") return "refunded";
    if (key === "refunded_partially") return "partially_refunded";
    return "pending";
  }
  const status = String(details.status ?? "").toLowerCase();
  if (status === "succeeded") return "succeeded";
  if (status === "failed") return "failed";
  if (status === "expired") return "expired";
  if (status === "returned") return "refunded";
  if (status === "partialreturned") return "partially_refunded";
  return "pending";
}

function verifyAmounts(provider: Provider, intent: Record<string, any>, details: Record<string, any>) {
  if (provider === "bog") {
    const currency = String(details.purchase_units?.currency_code ?? "");
    const requestAmount = Number(details.purchase_units?.request_amount);
    const transferAmount = Number(details.purchase_units?.transfer_amount);
    const received = Number.isFinite(transferAmount) && transferAmount > 0 ? transferAmount : requestAmount;
    return currency === intent.currency_code &&
      Number.isFinite(received) &&
      amountMinor(received) === Number(intent.amount_minor) &&
      String(details.external_order_id ?? "") === String(intent.merchant_order_reference);
  }
  return String(details.currency ?? "") === intent.currency_code &&
    amountMinor(details.amount) === Number(intent.amount_minor);
}

async function applyVerifiedStatus(
  admin: AdminClient,
  provider: Provider,
  intent: Record<string, any>,
  providerPaymentId: string,
  details: Record<string, any>,
) {
  const status = classifyStatus(provider, details);
  if (status === "succeeded" && !verifyAmounts(provider, intent, details)) {
    await admin.from("go_payment_intents").update({ status: "failed", updated_at: new Date().toISOString() }).eq("id", intent.id);
    throw new Error("BANK_PAYMENT_AMOUNT_OR_REFERENCE_MISMATCH");
  }
  const now = new Date().toISOString();
  const txStatus = status === "partially_refunded" ? "succeeded" :
    status === "refunded" ? "reversed" :
    status === "expired" ? "failed" : status;
  const { error: txUpdateError } = await admin.from("go_payment_provider_transactions")
    .update({ status: txStatus, verified_at: now, sanitized_metadata: {
      providerStatus: provider === "bog" ? details.order_status?.key : details.status,
      providerMethod: provider === "bog"
        ? details.payment_detail?.transfer_method?.key
        : details.paymentMethod,
      amountMinor: intent.amount_minor,
      currencyCode: intent.currency_code,
    }, updated_at: now })
    .eq("provider", provider).eq("provider_payment_id", providerPaymentId);
  if (txUpdateError) throw new Error("PAYMENT_TRANSACTION_UPDATE_FAILED");
  const { error: intentUpdateError } = await admin.from("go_payment_intents").update({
    status, verified_at: status === "succeeded" ? now : intent.verified_at,
    updated_at: now,
  }).eq("id", intent.id);
  if (intentUpdateError) throw new Error("PAYMENT_INTENT_UPDATE_FAILED");
  await admin.from("go_payment_attempts").update({
    status: status === "succeeded" ? "succeeded" :
      status === "refunded" ? "refunded" :
      status === "pending" ? "pending" :
      status === "expired" || status === "failed" ? "failed" : "pending",
    updated_at: now,
    provider_response: { verifiedStatus: status, providerPaymentId },
  }).eq("idempotency_key", intent.idempotency_key);

  if (status === "succeeded") {
    const { error: dispatchError } = await admin.rpc("go_dispatch_paid_card_ride", {
      p_ride_id: intent.ride_id,
      p_payment_intent_id: intent.id,
    });
    if (dispatchError) throw new Error("PAID_RIDE_DISPATCH_FAILED");
    // Gross collection is journaled to a clearing account. Driver/platform allocation
    // is posted separately once the approved commission policy is configured.
    const { data: existing } = await admin.from("go_financial_journals")
      .select("id,status").eq("source_type", "payment_intent").eq("source_id", intent.id).maybeSingle();
    if (!existing) {
      const { data: journal, error: journalError } = await admin.from("go_financial_journals")
        .insert({
          source_type: "payment_intent",
          source_id: intent.id,
          currency_code: intent.currency_code,
          description: `Verified ${provider.toUpperCase()} collection for ride ${intent.ride_id}`,
          status: "draft",
        }).select("id,status").single();
      if (journalError || !journal) throw new Error("FINANCIAL_JOURNAL_CREATE_FAILED");
      const { error: linesError } = await admin.from("go_financial_journal_lines").insert([
        { journal_id: journal.id, account_code: `bank_clearing.${provider}`, direction: "debit", amount_minor: intent.amount_minor, currency_code: intent.currency_code },
        { journal_id: journal.id, account_code: "ride_collections.unallocated", direction: "credit", amount_minor: intent.amount_minor, currency_code: intent.currency_code },
      ]);
      if (linesError) throw new Error("FINANCIAL_JOURNAL_LINES_FAILED");
      const { error: postError } = await admin.from("go_financial_journals")
        .update({ status: "posted" }).eq("id", journal.id);
      if (postError) throw new Error("FINANCIAL_JOURNAL_POST_FAILED");
    } else if (existing.status === "draft") {
      const { error: linesError } = await admin.from("go_financial_journal_lines").insert([
        { journal_id: existing.id, account_code: `bank_clearing.${provider}`, direction: "debit", amount_minor: intent.amount_minor, currency_code: intent.currency_code },
        { journal_id: existing.id, account_code: "ride_collections.unallocated", direction: "credit", amount_minor: intent.amount_minor, currency_code: intent.currency_code },
      ]);
      if (linesError) throw new Error("FINANCIAL_JOURNAL_LINES_FAILED");
      const { error: postError } = await admin.from("go_financial_journals")
        .update({ status: "posted" }).eq("id", existing.id);
      if (postError) throw new Error("FINANCIAL_JOURNAL_POST_FAILED");
    }
  }
  return status;
}

async function verifyAndApply(
  admin: ReturnType<typeof createClient>,
  provider: Provider,
  intent: Record<string, any>,
  providerPaymentId: string,
) {
  const details = provider === "bog"
    ? await getBogDetails(providerPaymentId)
    : await getTbcDetails(providerPaymentId);
  return await applyVerifiedStatus(admin, provider, intent, providerPaymentId, details);
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const requestUrl = new URL(req.url);
  if (req.method === "GET" && requestUrl.searchParams.get("return") === "1") {
    const html = `<!doctype html><html lang="ka"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="refresh" content="1;url=ge.moonride.passenger://payment-return">
<title>MOONRIDE GO</title></head><body style="font-family:Arial,sans-serif;background:#071b34;color:#eaf4ff;text-align:center;padding:48px 20px">
<h2>MOONRIDE GO</h2><p>გადახდის გვერდიდან დაბრუნდი აპლიკაციაში და შეამოწმე გადახდის სტატუსი.</p>
<p><a style="color:#4b9bff" href="ge.moonride.passenger://payment-return">აპლიკაციაში დაბრუნება</a></p>
</body></html>`;
    return new Response(html, { status: 200, headers: {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-store",
      "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'",
    }});
  }
  if (req.method !== "POST") return respond(405, { error: "Method not allowed." });

  const url = env("SUPABASE_URL");
  const anon = env("SUPABASE_ANON_KEY");
  const service = env("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !service) return respond(503, { error: "Payment service is not configured." });
  const admin = createClient<any>(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
  const providerQuery = requestUrl.searchParams.get("provider");
  const authorization = req.headers.get("Authorization");
  const isBankCallback = providerQuery === "bog" || providerQuery === "tbc";

  try {
    if (isBankCallback) {
      const provider = providerQuery as Provider;
      const rawBody = await req.text();
      let body: Record<string, any> = {};
      let bogSignatureVerified = false;
      if (provider === "bog") {
        const signature = req.headers.get("Callback-Signature");
        if (!signature) return respond(401, { error: "BOG callback signature is missing." });
        bogSignatureVerified = await verifyBogCallbackSignature(rawBody, signature);
        if (!bogSignatureVerified) return respond(401, { error: "Invalid bank callback signature." });
        // Validate the signature against the exact raw request body before parsing.
        body = json(JSON.parse(rawBody));
      } else {
        body = json(JSON.parse(rawBody));
      }
      const providerPaymentId = provider === "bog"
        ? String(body.body?.order_id ?? "")
        : String(body.PaymentId ?? body.paymentId ?? "");
      if (!providerPaymentId) return respond(400, { error: "Payment reference is missing." });

      const { data: tx, error: txError } = await admin.from("go_payment_provider_transactions")
        .select("payment_intent_id,provider_payment_id")
        .eq("provider", provider).eq("provider_payment_id", providerPaymentId).maybeSingle();
      if (txError || !tx) return respond(404, { error: "Payment reference was not found." });
      const { data: intent, error: intentError } = await admin.from("go_payment_intents")
        .select("*").eq("id", tx.payment_intent_id).maybeSingle();
      if (intentError || !intent) return respond(404, { error: "Payment request was not found." });

      const eventId = provider === "bog" ? providerPaymentId : providerPaymentId;
      const payloadHash = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(rawBody))))
        .map(b => b.toString(16).padStart(2, "0")).join("");
      const { error: eventError } = await admin.from("go_payment_webhook_events").insert({
        provider, provider_event_id: eventId, payload_sha256: payloadHash,
        signature_verified: provider === "bog" ? bogSignatureVerified : false, payment_intent_id: intent.id,
        sanitized_payload: { providerPaymentId },
      });
      if (eventError && !String(eventError.message).toLowerCase().includes("duplicate")) {
        return respond(500, { error: "Could not record payment notification." });
      }
      const status = await verifyAndApply(admin, provider, intent, providerPaymentId);
      await admin.from("go_payment_webhook_events").update({
        processing_status: "processed", processed_at: new Date().toISOString(),
      }).eq("provider", provider).eq("provider_event_id", eventId);
      return respond(200, { received: true, status });
    }

    if (!authorization?.startsWith("Bearer ")) return respond(401, { error: "Authentication required." });
    const userClient = createClient<any>(url, anon, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authorization } },
    });
    const token = authorization.slice(7);
    const { data: authData, error: authError } = await userClient.auth.getUser(token);
    if (authError || !authData.user) return respond(401, { error: "Session is invalid or expired." });
    const userId = authData.user.id;
    const { data: profile } = await userClient.from("profiles")
      .select("role,account_status").eq("id", userId).maybeSingle();
    if (profile?.role !== "passenger" || profile.account_status !== "active") {
      return respond(403, { error: "An active passenger account is required." });
    }

    const body = json(await req.json());
    if (body.action === "create_payment") {
      const rideId = typeof body.rideId === "string" ? body.rideId : "";
      const provider = body.provider === "bog" || body.provider === "tbc" ? body.provider as Provider : null;
      if (!rideId || !provider) return respond(400, { error: "Ride and payment provider are required." });
      const expectedMethod = provider === "bog" ? "bog_card" : "tbc_card";
      const { data: ride, error: rideError } = await admin.from("go_rides")
        .select("id,passenger_id,payment_method,payment_status,status,fare_amount,currency_code")
        .eq("id", rideId).maybeSingle();
      if (rideError || !ride || ride.passenger_id !== userId) return respond(404, { error: "Ride not found." });
      if (ride.payment_method !== expectedMethod || ride.payment_status !== "pending" || ride.status !== "requested") {
        return respond(409, { error: "Ride is not awaiting this card payment." });
      }
      const flagKey = provider === "bog" ? "payment.bog" : "payment.tbc";
      const { data: flag } = await admin.from("go_app_feature_flags")
        .select("is_enabled,is_available").eq("feature_key", flagKey).maybeSingle();
      if (!flag?.is_enabled || !flag?.is_available) return respond(409, { error: "This bank payment method is not enabled yet." });

      const nowIso = new Date().toISOString();
      await admin.from("go_payment_intents").update({
        status: "expired", updated_at: nowIso,
      }).eq("ride_id", ride.id).eq("provider", provider)
        .in("status", ["created", "pending"]).lte("expires_at", nowIso);

      const { data: activeIntent } = await admin.from("go_payment_intents")
        .select("id,checkout_url,status,expires_at")
        .eq("ride_id", ride.id).eq("provider", provider)
        .in("status", ["created", "pending", "authorized"])
        .order("created_at", { ascending: false }).limit(1).maybeSingle();
      if (activeIntent?.checkout_url &&
          (!activeIntent.expires_at || new Date(activeIntent.expires_at).getTime() > Date.now())) {
        return respond(200, {
          paymentIntentId: activeIntent.id,
          checkoutUrl: activeIntent.checkout_url,
          provider,
          status: "pending",
          expiresAt: activeIntent.expires_at,
        });
      }

      const idem = typeof body.idempotencyKey === "string" && body.idempotencyKey.length >= 16
        ? body.idempotencyKey.slice(0, 100) : crypto.randomUUID();
      const { data: prior } = await admin.from("go_payment_intents")
        .select("id,provider,checkout_url,status,expires_at,merchant_order_reference")
        .eq("idempotency_key", idem)
        .eq("ride_id", ride.id).eq("provider", provider).eq("passenger_id", userId).maybeSingle();
      if (prior?.checkout_url && prior.status === "pending" &&
          (!prior.expires_at || new Date(prior.expires_at).getTime() > Date.now())) {
        return respond(200, { paymentIntentId: prior.id, checkoutUrl: prior.checkout_url, provider: prior.provider, status: prior.status });
      }

      const minor = amountMinor(ride.fare_amount);
      if (!Number.isSafeInteger(minor) || minor <= 0) return respond(409, { error: "Ride amount is not payable by card." });
      const intentId = crypto.randomUUID();
      const merchantRef = `MR${provider.toUpperCase()}${intentId.replaceAll("-", "").slice(0, 20)}`;
      const { data: intent, error: intentError } = await admin.from("go_payment_intents").insert({
        id: intentId, ride_id: ride.id, passenger_id: userId, provider,
        amount_minor: minor, currency_code: ride.currency_code, status: "created",
        idempotency_key: idem, merchant_order_reference: merchantRef,
        expires_at: new Date(Date.now() + 12 * 60 * 1000).toISOString(),
      }).select("*").single();
      if (intentError || !intent) {
        const { data: concurrent } = await admin.from("go_payment_intents")
          .select("id,checkout_url,status,expires_at")
          .eq("ride_id", ride.id).eq("provider", provider)
          .in("status", ["created", "pending", "authorized"])
          .order("created_at", { ascending: false }).limit(1).maybeSingle();
        if (concurrent?.checkout_url) {
          return respond(200, {
            paymentIntentId: concurrent.id, checkoutUrl: concurrent.checkout_url,
            provider, status: concurrent.status, expiresAt: concurrent.expires_at,
          });
        }
        return respond(409, { error: "გადახდის მოთხოვნა უკვე მზადდება. რამდენიმე წამში სცადე ხელახლა." });
      }

      try {
        const bankOrder = provider === "bog"
          ? await createBogOrder(intent, ride)
          : await createTbcOrder(intent, ride);
        const { error: txInsertError } = await admin.from("go_payment_provider_transactions").insert({
          payment_intent_id: intent.id, provider, provider_payment_id: bankOrder.providerPaymentId,
          amount_minor: minor, currency_code: ride.currency_code, status: "pending",
          sanitized_metadata: bankOrder.sanitized,
        });
        if (txInsertError) throw new Error("PAYMENT_TRANSACTION_SAVE_FAILED");
        await admin.from("go_payment_intents").update({
          status: "pending", checkout_url: bankOrder.checkoutUrl, updated_at: new Date().toISOString(),
        }).eq("id", intent.id);
        await admin.from("go_payment_attempts").insert({
          ride_id: ride.id, user_id: userId, provider, amount: ride.fare_amount,
          currency_code: ride.currency_code, status: "pending",
          provider_payment_id: bankOrder.providerPaymentId, checkout_url: bankOrder.checkoutUrl,
          idempotency_key: idem, provider_response: bankOrder.sanitized,
        });
        return respond(200, {
          paymentIntentId: intent.id, checkoutUrl: bankOrder.checkoutUrl,
          provider, status: "pending", expiresAt: intent.expires_at,
        });
      } catch (error) {
        await admin.from("go_payment_intents").update({
          status: "failed", updated_at: new Date().toISOString(),
          metadata: { creationError: error instanceof Error ? error.message : "provider_error" },
        }).eq("id", intent.id);
        return respond(503, { error: safeBankError });
      }
    }

    if (body.action === "verify_payment") {
      const intentId = typeof body.paymentIntentId === "string" ? body.paymentIntentId : "";
      if (!intentId) return respond(400, { error: "Payment request is required." });
      const { data: intent } = await admin.from("go_payment_intents")
        .select("*").eq("id", intentId).eq("passenger_id", userId).maybeSingle();
      if (!intent) return respond(404, { error: "Payment request not found." });
      const { data: tx } = await admin.from("go_payment_provider_transactions")
        .select("provider_payment_id").eq("payment_intent_id", intent.id).maybeSingle();
      if (!tx?.provider_payment_id) return respond(409, { error: "Bank payment reference is not ready." });
      const status = await verifyAndApply(admin, intent.provider as Provider, intent, tx.provider_payment_id);
      return respond(200, { paymentIntentId: intent.id, status });
    }

    return respond(400, { error: "Unsupported payment action." });
  } catch (error) {
    const code = error instanceof Error ? error.message : "PAYMENT_SERVICE_ERROR";
    if (code === "BANK_PAYMENT_AMOUNT_OR_REFERENCE_MISMATCH") {
      return respond(409, { error: "ბანკის მიერ დადასტურებული თანხა შეკვეთას არ ემთხვევა. გადახდა შეჩერებულია." });
    }
    return respond(503, { error: safeBankError });
  }
});
