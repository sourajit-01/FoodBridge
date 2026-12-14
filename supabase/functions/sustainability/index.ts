import { createClient } from "npm:@supabase/supabase-js@2.89.0";

const topics = {
  prevention: "Give practical ideas for an organization to measure and prevent avoidable food waste before surplus is produced.",
  coordination: "Suggest process improvements for food-rescue partners to coordinate pickups and cut avoidable mileage. Do not discuss safety or handling.",
  packaging: "Explain how a food-rescue program can design and evaluate a reusable transit-container return program. Discuss logistics only, not contact with food.",
  measurement: "Explain simple aggregate indicators to track avoided waste and food-rescue coordination. Do not estimate emissions or claim measured impact.",
} as const;

const cors = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "POST, OPTIONS",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
};
function reply(status: number, body: unknown) {
  return Response.json(body, { status, headers: { ...cors, "cache-control": "private, no-store" } });
}

/** Bounded byte reader; do not rely on a caller-supplied Content-Length. */
async function readTopic(request: Request): Promise<keyof typeof topics | null> {
  const reader = request.body?.getReader();
  if (!reader) return null;
  const bytes = new Uint8Array(128);
  let offset = 0;
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      if (offset + value.length > bytes.length) {
        void reader.cancel().catch(() => {});
        return null;
      }
      bytes.set(value, offset);
      offset += value.length;
    }
    const data = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes.subarray(0, offset)));
    if (!data || typeof data !== "object" || Array.isArray(data) ||
        Object.keys(data).length !== 1 || typeof data.topic !== "string" ||
        !Object.hasOwn(topics, data.topic)) return null;
    return data.topic as keyof typeof topics;
  } catch {
    return null;
  }
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (request.method !== "POST") return reply(405, { code: "method" });
  const token = request.headers.get("authorization")?.match(/^Bearer ([^ ]+)$/i)?.[1];
  if (!token) return reply(401, { code: "sign_in" });
  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anon = Deno.env.get("SUPABASE_ANON_KEY");
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anon || !service) return reply(503, { code: "unconfigured" });
    const auth = { persistSession: false, autoRefreshToken: false };
    const client = createClient(url, anon, { auth });
    const { data, error } = await client.auth.getUser(token);
    if (error || !data.user || data.user.is_anonymous) return reply(401, { code: "sign_in" });
    const topic = await readTopic(request);
    if (!topic) return reply(400, { code: "invalid_topic" });

    const key = Deno.env.get("GEMINI_API_KEY");
    const model = Deno.env.get("GEMINI_SUSTAINABILITY_MODEL");
    if (!key || !model || !/^gemini-[a-z0-9.-]{3,60}$/.test(model)) {
      return reply(503, { code: "unconfigured" });
    }
    const admin = createClient(url, service, { auth });
    const quota = await admin.rpc("fb_take_sustainability_quota", { p_user: data.user.id });
    if (quota.error) return reply(503, { code: "unavailable" });
    if (quota.data !== true) return reply(429, { code: "quota" });

    const response = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
      {
        method: "POST",
        headers: { "content-type": "application/json", "x-goog-api-key": key },
        signal: AbortSignal.timeout(9000),
        body: JSON.stringify({
          systemInstruction: {
            parts: [{ text: "You write general sustainability education for food rescue programs. Give 2 or 3 short practical actions as plain text, no headings or links, maximum 85 words. Never evaluate food, images, individual donations, or safety. Do not discuss consumption, storage temperature, shelf life, food handling, legal compliance, or certification. Do not invent data, measurements, savings, or local requirements." }],
          },
          contents: [{ parts: [{ text: topics[topic] }] }],
          generationConfig: { temperature: 0.3, candidateCount: 1, maxOutputTokens: 280 },
        }),
      },
    );
    if (!response.ok) return reply(response.status === 429 ? 429 : 502, { code: "unavailable" });
    const result = await response.json();
    const candidate = result.candidates?.[0];
    const answer = candidate?.content?.parts?.filter(
      (part: { text?: unknown; thought?: boolean }) => typeof part.text === "string" && !part.thought,
    ).map((part: { text: string }) => part.text).join("").trim();
    if (candidate?.finishReason !== "STOP" || !answer || answer.length > 1100 ||
        /https?:|(?:°\s*[fc]|\btemperatures?\b|\bedible\b|\bexpiry\b|\bshelf[ -]life\b|\bsafe(?:ty|ly)?\b|\bcertif\w*\b)/i.test(answer)) {
      return reply(502, { code: "unavailable" });
    }
    return reply(200, { answer });
  } catch {
    return reply(502, { code: "unavailable" });
  }
});
