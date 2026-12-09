// VivaLift coach proxy: the only place the Anthropic API key exists.
// The app sends { system, messages, tools }; this Worker pins the model and token budget,
// rate-limits per IP, and forwards to the Anthropic Messages API.

const MODEL = "claude-sonnet-5-5";
const MAX_TOKENS = 2048;
const MAX_BODY_BYTES = 256 * 1024;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== "POST" || url.pathname !== "/v1/coach") {
      return json({ error: "not_found" }, 404);
    }

    if (!env.APP_TOKEN || request.headers.get("X-VivaLift-Token") !== env.APP_TOKEN) {
      return json({ error: "unauthorized" }, 401);
    }

    if (env.RATE_LIMITER) {
      const key = request.headers.get("CF-Connecting-IP") ?? "unknown";
      const { success } = await env.RATE_LIMITER.limit({ key });
      if (!success) return json({ error: "rate_limited" }, 429);
    }

    const raw = await request.text();
    if (raw.length > MAX_BODY_BYTES) return json({ error: "too_large" }, 413);

    let body;
    try {
      body = JSON.parse(raw);
    } catch {
      return json({ error: "bad_json" }, 400);
    }

    const { system, messages, tools } = body ?? {};
    if (typeof system !== "string" || !Array.isArray(messages) || !Array.isArray(tools)) {
      return json({ error: "bad_request" }, 400);
    }

    const upstream = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": env.ANTHROPIC_API_KEY,
        "anthropic-version": "2023-06-01",
      },
      // Only these fields are forwarded, so the app can't choose a pricier model or bigger budget.
      body: JSON.stringify({ model: MODEL, max_tokens: MAX_TOKENS, system, messages, tools }),
    });

    if (!upstream.ok) {
      // Log details for `wrangler tail`, but don't leak upstream errors to the client.
      console.error("Anthropic error", upstream.status, await upstream.text());
      return json({ error: "upstream_error" }, upstream.status === 429 ? 429 : 502);
    }

    return new Response(upstream.body, {
      status: 200,
      headers: { "content-type": "application/json" },
    });
  },
};

function json(value, status) {
  return new Response(JSON.stringify(value), {
    status,
    headers: { "content-type": "application/json" },
  });
}
