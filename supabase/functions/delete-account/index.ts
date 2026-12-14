import { createClient } from "npm:@supabase/supabase-js@2.89.0";

const headers = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "POST, OPTIONS",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "cache-control": "no-store",
};

function reply(status: number, data: unknown) {
  return Response.json(data, { status, headers });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers });
  if (request.method !== "POST") return reply(405, { error: "Method not allowed." });
  const token = request.headers.get("authorization")?.match(/^Bearer (.+)$/i)?.[1];
  if (!token) return reply(401, { error: "Authentication required." });
  const service = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  try {
    const { data: { user }, error } = await service.auth.getUser(token);
    if (error || !user || user.is_anonymous) return reply(401, { error: "Authentication required." });
    const { error: prep } = await service.rpc("fb_prepare_deletion", { account_id: user.id });
    if (prep) throw prep;
    for (const bucket of ["donation-media", "chat-media", "verification-docs"]) {
      // Each user's folder is flat. Always remove from the first page.
      while (true) {
        const { data, error: listing } = await service.storage.from(bucket).list(user.id, { limit: 100 });
        if (listing) throw listing;
        if (!data?.length) break;
        const { error: removal } = await service.storage.from(bucket).remove(data.map((item) => `${user.id}/${item.name}`));
        if (removal) throw removal;
      }
    }
    const { error: deletion } = await service.auth.admin.deleteUser(user.id);
    if (deletion) throw deletion;
    return reply(200, { ok: true });
  } catch {
    return reply(500, { error: "Account deletion could not be completed. Retry from account settings." });
  }
});
