import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

const respond = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: cors });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return respond(405, { error: "Method not allowed." });

  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return respond(401, { error: "Authentication required." });
  }

  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !service) {
    return respond(503, { error: "Account registration is temporarily unavailable." });
  }

  const token = authorization.slice(7);
  const userClient = createClient(url, anon, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authorization } },
  });
  const adminClient = createClient(url, service, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  try {
    const { data: authData, error: authError } = await userClient.auth.getUser(token);
    const user = authData?.user;
    if (authError || !user) return respond(401, { error: "Session is invalid or expired." });

    const body = await req.json().catch(() => ({}));
    const fullName = typeof body?.full_name === "string"
      ? body.full_name.trim().replace(/\\s+/g, " ").slice(0, 120)
      : "";
    if (fullName.length < 3 || fullName.split(" ").length < 2) {
      return respond(400, { error: "Enter the driver's first and last name." });
    }

    const provider = String(user.app_metadata?.provider ?? "");
    const phoneConfirmed = Boolean(user.phone && user.phone_confirmed_at);
    if (provider === "phone" && !phoneConfirmed) {
      return respond(403, { error: "Verify the phone number before registering as a driver." });
    }

    const { data: existing, error: profileReadError } = await adminClient
      .from("profiles")
      .select("id,role,account_status")
      .eq("id", user.id)
      .maybeSingle();

    if (profileReadError) return respond(500, { error: "Could not verify the account profile." });
    if (existing?.account_status === "suspended") {
      return respond(403, { error: "This account is suspended." });
    }
    if (existing && !["passenger", "driver"].includes(existing.role)) {
      return respond(403, { error: "This account cannot be registered as a driver." });
    }

    const profileValues: Record<string, unknown> = {
      id: user.id,
      full_name: fullName,
      role: "driver",
    };
    if (user.email) profileValues.email = user.email;
    if (phoneConfirmed) profileValues.phone = user.phone;

    const { error: upsertError } = await adminClient
      .from("profiles")
      .upsert(profileValues, { onConflict: "id" });
    if (upsertError) return respond(500, { error: "Could not create the driver account." });

    return respond(200, {
      success: true,
      role: "driver",
      phoneVerified: phoneConfirmed,
      applicationRequired: true,
    });
  } catch {
    return respond(400, { error: "Driver registration could not be completed." });
  }
});
