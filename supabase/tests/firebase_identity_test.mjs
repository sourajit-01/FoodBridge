import { test } from "node:test";
import assert from "node:assert/strict";
const now = Math.floor(Date.now() / 1000);
const env = { FOODBRIDGE_FIREBASE_PROJECT_ID: "test-project", FOODBRIDGE_FIREBASE_API_KEY: "test-key", FOODBRIDGE_IDENTITY_SECRET: "unit-test-only-never-use-this-in-live-config-123" };
globalThis.Deno = { env: { get: (key) => env[key] } };
const { firebaseIdentity } = await import("../functions/_shared/firebase_identity.ts");
const good = { sub: "user-a", aud: "test-project", iss: "https://securetoken.google.com/test-project", exp: now + 300, auth_time: now - 30, firebase: { sign_in_provider: "password" } };
const token = (edits = {}) => "e30." + Buffer.from(JSON.stringify({ ...good, ...edits })).toString("base64url") + ".mock_signature";
const validUser = { localId: "user-a", emailVerified: true, validSince: String(now - 60) };
let calls, remoteStatus, remoteUser;
globalThis.fetch = async (url, options) => {
  calls++;
  assert.equal(url.origin, "https://identitytoolkit.googleapis.com");
  assert.equal(url.pathname, "/v1/accounts:lookup");
  assert.equal(url.searchParams.get("key"), "test-key");
  assert.ok(JSON.parse(options.body).idToken);
  return Response.json({ users: [remoteUser] }, { status: remoteStatus });
};

test("Firebase proof verification and stable account mapping", async () => {
  calls = 0; remoteStatus = 200; remoteUser = validUser;
  const first = await firebaseIdentity(token());
  assert.deepEqual(first, await firebaseIdentity(token()));
  assert.match(first.email, /^fb-[a-f0-9]{52}@firebase\.foodbridge\.invalid$/);
  assert.equal(calls, 2);
  remoteUser = { ...validUser, localId: "user-b" };
  const second = await firebaseIdentity(token({ sub: "user-b" }));
  assert.notEqual(second.identity, first.identity);
});
test("wrong project, expired tokens and non-password sign-in fail before provider calls", async () => {
  calls = 0;
  for (const malformed of [
    "bad", token({ aud: "other" }), token({ exp: now - 1 }),
    token({ firebase: { sign_in_provider: "anonymous" } }),
  ]) await assert.rejects(firebaseIdentity(malformed), { status: 401 });
  assert.equal(calls, 0);
});
test("provider rejection, mismatched subject, revoked or unverified accounts are blocked", async () => {
  remoteStatus = 400; remoteUser = validUser;
  await assert.rejects(firebaseIdentity(token()), { status: 401 });
  remoteStatus = 200; remoteUser = { ...validUser, localId: "not-user-a" };
  await assert.rejects(firebaseIdentity(token()), { status: 401 });
  remoteUser = { ...validUser, validSince: String(now - 10) };
  await assert.rejects(firebaseIdentity(token()), { status: 401 });
  remoteUser = { ...validUser, emailVerified: false };
  await assert.rejects(firebaseIdentity(token()), { status: 403 });
});
