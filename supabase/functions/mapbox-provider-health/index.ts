import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const headers = {
  "Content-Type": "application/json",
  "Cache-Control": "no-store",
};

Deno.serve((req: Request) => {
  if (req.method !== "GET") {
    return new Response(JSON.stringify({ error: "Method not allowed." }), {
      status: 405, headers,
    });
  }

  const token = (Deno.env.get("MAPBOX_ACCESS_TOKEN") ?? "").trim();
  const tokenType = token.startsWith("sk.")
    ? "secret"
    : token.startsWith("pk.")
      ? "public"
      : token.length > 0
        ? "unrecognized"
        : "missing";

  return new Response(JSON.stringify({
    provider: "mapbox",
    serverTokenConfigured: tokenType === "secret",
    serverTokenType: tokenType,
    routingDeploymentReady: tokenType === "secret",
    note: "Presence check only. No Mapbox API request is made.",
  }), { status: tokenType === "secret" ? 200 : 503, headers });
});