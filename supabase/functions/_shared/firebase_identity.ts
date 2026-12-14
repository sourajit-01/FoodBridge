export class FirebaseIdentityError extends Error {
  readonly status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}
export function firebaseSettings() {
  const project = Deno.env.get("FOODBRIDGE_FIREBASE_PROJECT_ID");
  const key = Deno.env.get("FOODBRIDGE_FIREBASE_API_KEY");
  const secret = Deno.env.get("FOODBRIDGE_IDENTITY_SECRET");
  if (!project || !key || !secret || secret.length < 43) {
    throw new FirebaseIdentityError(503, "Firebase sign-in is not configured.");
  }
  return { project, key, secret };
}
export async function firebaseIdentity(token: string) {
  const { project, key, secret } = firebaseSettings();
  if (token.length > 8192 || !/^[\w-]+\.[\w-]+\.[\w-]+$/.test(token)) {
    throw new FirebaseIdentityError(401, "Sign in again to continue.");
  }
  // Only use claim fields after Google's API has validated this exact token.
  let claims;
  try {
    const body = token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    claims = JSON.parse(atob(body));
  } catch {
    throw new FirebaseIdentityError(401, "Sign in again to continue.");
  }
  if (claims.aud !== project || claims.iss !== `https://securetoken.google.com/${project}` ||
      typeof claims.sub !== "string" || !claims.sub || claims.sub.length > 128 ||
      !Number.isFinite(claims.exp) || claims.exp <= Date.now() / 1000 ||
      claims.firebase?.sign_in_provider !== "password") {
    throw new FirebaseIdentityError(401, "Sign in again to continue.");
  }
  const endpoint = new URL("https://identitytoolkit.googleapis.com/v1/accounts:lookup");
  endpoint.searchParams.set("key", key);
  const upstream = await fetch(endpoint, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ idToken: token }),
    signal: AbortSignal.timeout(8000),
  });
  if (upstream.status === 429 || upstream.status >= 500) {
    throw new FirebaseIdentityError(503, "Sign-in is temporarily unavailable.");
  }
  if (!upstream.ok) throw new FirebaseIdentityError(401, "Sign in again to continue.");
  const payload = await upstream.json();
  const user = payload.users?.[0];
  if (!user || user.localId !== claims.sub || user.disabled ||
      !Number.isFinite(claims.auth_time) ||
      Number(user.validSince ?? 0) > claims.auth_time) {
    throw new FirebaseIdentityError(401, "Sign in again to continue.");
  }
  if (user.emailVerified !== true) {
    throw new FirebaseIdentityError(403, "Verify your email before signing in.");
  }
  const encoder = new TextEncoder();
  const hmac = await crypto.subtle.importKey("raw", encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const signature = await crypto.subtle.sign("HMAC", hmac, encoder.encode(`${project}:${user.localId}`));
  const identity = Array.from(new Uint8Array(signature), (b) => b.toString(16).padStart(2, "0")).join("");
  return { identity, email: `fb-${identity.slice(0, 52)}@firebase.foodbridge.invalid` };
}
