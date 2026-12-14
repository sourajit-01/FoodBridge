import { createClient } from "npm:@supabase/supabase-js@2.89.0";
import { firebaseIdentity, FirebaseIdentityError } from "../_shared/firebase_identity.ts";

const headers = { "cache-control": "no-store" };

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response(null, { status: 405, headers });
  const token = request.headers.get("x-foodbridge-firebase-token");
  if (!token) return Response.json({ error: "Authentication required." }, { status: 401, headers });
  try {
    const { identity, email } = await firebaseIdentity(token);
    const service = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false, autoRefreshToken: false } });
    // Supabase accounts retain their UUIDs. Do not identify or merge accounts by user email.
    const { data: existing, error: lookupError } = await service.rpc("fb_lookup_firebase_account", { synthetic_email: email });
    if (lookupError) throw lookupError;
    if (!existing) {
      const { error } = await service.auth.admin.createUser({
        email, email_confirm: true, app_metadata: { foodbridge_firebase: identity },
      });
      // The admin create is atomic; on simultaneous requests the subsequent check
      // verifies ownership rather than blindly trusting a duplicate-email error.
      if (error && error.code !== "email_exists" && error.code !== "user_already_exists") throw error;
    }
    const { data: owner, error: ownerError } = await service.rpc("fb_lookup_firebase_account", { synthetic_email: email });
    if (ownerError) throw ownerError;
    if (owner !== identity) throw new FirebaseIdentityError(409, "This sign-in cannot be linked.");
    const { data, error } = await service.auth.admin.generateLink({ type: "magiclink", email });
    if (error || !data?.properties?.hashed_token || data.user?.app_metadata?.foodbridge_firebase !== identity) throw error ?? new Error("Account unavailable");
    // Returning a short-lived, one-time proof lets the client establish a normal
    // Supabase session. The generated email link is never sent.
    return Response.json({ token_hash: data.properties.hashed_token }, { headers });
  } catch (error) {
    const reason = error instanceof FirebaseIdentityError ? error : new FirebaseIdentityError(503, "Sign-in is temporarily unavailable.");
    return Response.json({ error: reason.message }, { status: reason.status, headers });
  }
});
