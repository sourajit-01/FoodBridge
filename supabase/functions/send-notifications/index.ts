import { createClient } from "npm:@supabase/supabase-js@2.89.0";
import { JWT } from "npm:google-auth-library@9.15.1";
import { timingSafeEqual } from "node:crypto";

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = Deno.env.get("FOODBRIDGE_PUSH_SECRET");
  const provided = request.headers.get("x-foodbridge-job") ?? "";
  const encoder = new TextEncoder();
  if (!secret || secret.length < 32 || encoder.encode(provided).length !== encoder.encode(secret).length ||
      !timingSafeEqual(encoder.encode(provided), encoder.encode(secret))) {
    return new Response("Forbidden", { status: 403 });
  }
  const service = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  try {
    const { error: houseError } = await service.rpc("fb_housekeeping");
    if (houseError) throw houseError;
    const credentials = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT_JSON") ?? "{}");
    if (!credentials.client_email || !credentials.private_key || !credentials.project_id) {
      return Response.json({ housekeeping: true, pushConfigured: false });
    }
    const auth = new JWT({
      email: credentials.client_email, key: credentials.private_key,
      scopes: ["https://www.googleapis.com/auth/firebase.messaging"],
    });
    const { token } = await auth.getAccessToken();
    if (!token) throw new Error("FCM token unavailable");
    const { data, error } = await service.rpc("fb_push_batch");
    if (error) throw error;
    let delivered = 0;
    let retry = 0;
    for (const item of data ?? []) {
      let transient = false;
      let successful = false;
      for (const device of item.tokens) {
        try {
          const result = await fetch(`https://fcm.googleapis.com/v1/projects/${credentials.project_id}/messages:send`, {
            method: "POST",
            headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
            signal: AbortSignal.timeout(8000),
            body: JSON.stringify({ message: { token: device, notification: { title: item.title, body: "Open FoodBridge for details." } } }),
          });
          if (result.ok) { delivered++; successful = true; }
          else if (result.status === 404) await service.from("device_tokens").delete().eq("token", device);
          else if (result.status === 429 || result.status >= 500) transient = true;
        } catch { transient = true; }
      }
      if (transient && !successful) {
        const response = await service.rpc("fb_push_retry", { nid: item.id });
        if (response.error) throw response.error;
        retry++;
      }
    }
    return Response.json({ delivered, retry });
  } catch {
    return Response.json({ error: "Notification job failed" }, { status: 500 });
  }
});
