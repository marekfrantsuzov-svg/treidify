import { expect, request as pwRequest, test, type APIRequestContext } from "@playwright/test";
import { grantPlan, uniqueEmail } from "./helpers";

/**
 * The iOS app's API contract, exercised exactly as the app calls it: Better Auth endpoints for sign-up and sign-in,
 * then /api/mobile/v1 with "Authorization: Bearer <token>" and no cookies at all. Covers the waitlist gate, the
 * dashboard and feature screens, community reporting/blocking, push device registration, the App Store endpoints
 * refusing forged purchases, universal-links file, and in-app account deletion revoking every session.
 */
const PASSWORD = "a-long-test-passphrase-42";
const ORIGIN = { Origin: process.env.E2E_BASE_URL ?? "http://localhost:3000" };

async function outboxLink(api: APIRequestContext, email: string, part: string) {
  for (let i = 0; i < 40; i++) {
    const html = (await (await api.get("/dev/outbox")).text()).replaceAll("&amp;", "&");
    for (const b of html.split('data-testid="mail"').filter((x) => x.includes(email))) {
      const m = b.match(new RegExp(`https?://[^\\s"<]*${part}[^\\s"<]*`));
      if (m) return m[0];
    }
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error(`no ${part} mail for ${email}`);
}

async function signUpAndToken(base: string, name: string) {
  // Each simulated phone gets its own client address, so these sign-ups don't use up the per-IP sign-up limit the
  // browser journeys in the same run depend on (Better Auth keys its rate limits on x-forwarded-for).
  const ip = `10.77.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250) + 1}`;
  const anon = await pwRequest.newContext({ baseURL: base, extraHTTPHeaders: { "x-forwarded-for": ip } });
  const email = uniqueEmail("ios");
  const up = await anon.post("/api/auth/sign-up/email", { data: { name, email, password: PASSWORD }, headers: ORIGIN });
  expect(up.status(), await up.text()).toBe(200);
  const verify = await outboxLink(anon, email, "/api/auth/verify-email");
  await anon.get(verify, { maxRedirects: 0 });
  await anon.dispose();
  // A brand-new context: no cookies, exactly like the app's URLSession with its own storage.
  const app = await pwRequest.newContext({ baseURL: base, extraHTTPHeaders: { "x-forwarded-for": ip } });
  const si = await app.post("/api/auth/sign-in/email", { data: { email, password: PASSWORD }, headers: ORIGIN });
  expect(si.status(), await si.text()).toBe(200);
  const token = si.headers()["set-auth-token"] ?? (await si.json()).token;
  expect(token).toBeTruthy();
  await app.dispose();
  const authed = await pwRequest.newContext({ baseURL: base, extraHTTPHeaders: { Authorization: `Bearer ${token}`, ...ORIGIN }, storageState: { cookies: [], origins: [] } });
  return { email, token: token as string, api: authed };
}

test("iOS API contract: sign-in, gated data, community safety, purchases, deletion", async ({ baseURL }, info) => {
  test.skip(info.project.name !== "desktop", "API-only; runs once.");
  test.setTimeout(240_000);
  const { email, api } = await signUpAndToken(baseURL!, "Ios Tester");

  // Signed in but on the waitlist: profile works, member data is refused with a machine-readable state.
  const me = await (await api.get("/api/mobile/v1/me")).json();
  expect(me.user.email).toBe(email.toLowerCase());
  expect(me.access).toMatchObject({ allowed: false, state: "pending" });
  const gated = await api.get("/api/mobile/v1/dashboard");
  expect(gated.status()).toBe(403);
  expect((await gated.json()).code).toBe("access_inactive");
  expect((await api.patch("/api/mobile/v1/me", { data: { timezone: "Europe/Tallinn", riskAcknowledged: true, aiConsent: false } })).status()).toBe(200);

  const billing = await (await api.get("/api/mobile/v1/billing")).json();
  expect(billing.appAccountToken).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
  expect(billing.products.map((p: { id: string }) => p.id)).toContain("com.treidify.app.premium.monthly");

  // A forged purchase never grants access.
  const forged = await api.post("/api/mobile/v1/billing/apple", { data: { transactions: [{ signedTransaction: "eyJhbGciOiJFUzI1NiJ9.eyJwcm9kdWN0SWQiOiJ4In0.c2ln" }] } });
  expect(forged.status()).toBe(400);
  expect((await api.get("/api/mobile/v1/dashboard")).status()).toBe(403);
  const hook = await api.post("/api/webhooks/app-store", { data: { signedPayload: "eyJhbGciOiJFUzI1NiJ9.e30.c2lnbmF0dXJl" } });
  expect(hook.status()).toBe(400);

  // Approved with Premium (what the owner's panel writes): every screen answers.
  await grantPlan(email, "premium", 7);
  const me2 = await (await api.get("/api/mobile/v1/me")).json();
  expect(me2.access).toMatchObject({ allowed: true, plan: "premium" });
  expect(me2.profile).toMatchObject({ timezone: "Europe/Tallinn", onboarded: true, aiConsent: false });

  const dash = await api.get("/api/mobile/v1/dashboard?period=30D");
  expect(dash.status(), await dash.text()).toBe(200);
  const d = await dash.json();
  expect(Array.isArray(d.accounts)).toBe(true);
  expect(d.panel).toBeNull(); // no account connected: no invented figures
  expect(["live", "sample", "error"]).toContain(d.market.mode);

  for (const path of ["/api/mobile/v1/accounts", "/api/mobile/v1/market", "/api/mobile/v1/coach", "/api/mobile/v1/community", "/api/mobile/v1/notifications", "/api/mobile/v1/performance"]) {
    const r = await api.get(path);
    expect(r.status(), `${path}: ${await r.text()}`).toBe(200);
  }
  // AI features need explicit consent first (guideline 5.1.2(i)).
  const coachGen = await api.post("/api/mobile/v1/coach", { data: { period: "weekly" } });
  expect(coachGen.status()).toBe(412);
  expect((await coachGen.json()).code).toBe("ai_consent_required");

  // Community: filter, post, report, block.
  const bad = await api.post("/api/mobile/v1/community", { data: { text: "Guaranteed profit, DM me on telegram" } });
  expect(bad.status()).toBe(422);
  const post = await api.post("/api/mobile/v1/community", { data: { text: `Watching the 1H buy zone on gold today ${Date.now()}` } });
  expect(post.status(), await post.text()).toBe(201);

  const other = await signUpAndToken(baseURL!, "Other Poster");
  await grantPlan(other.email, "essential", 7);
  const otherText = `Other poster note ${Date.now()}`;
  expect((await other.api.post("/api/mobile/v1/community", { data: { text: otherText } })).status()).toBe(201);
  const feed = await (await api.get("/api/mobile/v1/community")).json();
  const theirs = feed.posts.find((p: { body: string }) => p.body === otherText);
  expect(theirs).toBeTruthy();
  const rep = await api.post("/api/mobile/v1/community/report", { data: { targetType: "post", targetId: theirs.id, reason: "spam" } });
  expect(rep.status(), await rep.text()).toBe(200);
  expect((await api.post("/api/mobile/v1/community/blocks", { data: { userId: theirs.author.id } })).status()).toBe(200);
  const feed2 = await (await api.get("/api/mobile/v1/community")).json();
  expect(feed2.posts.some((p: { body: string }) => p.body === otherText)).toBe(false);
  // Blocking works both ways.
  const theirFeed = await (await other.api.get("/api/mobile/v1/community")).json();
  expect(theirFeed.posts.some((p: { author: { id: string } }) => p.author.id === me.user.id)).toBe(false);
  expect((await api.get("/api/mobile/v1/community/moderation")).status()).toBe(403);

  // Push registration and preferences.
  expect((await api.post("/api/mobile/v1/devices", { data: { token: "a".repeat(64), environment: "sandbox", appVersion: "1.0.0" } })).status()).toBe(200);
  const prefs = (await (await api.get("/api/mobile/v1/notifications")).json()).prefs;
  expect(prefs.find((p: { id: string }) => p.id === "account").push).toBe(true);

  // Universal links file is served without a redirect.
  const aasa = await api.get("/.well-known/apple-app-site-association", { maxRedirects: 0 });
  expect(aasa.status()).toBe(200);
  expect(await aasa.json()).toHaveProperty("applinks");

  // Deletion: wrong password refused, right password deletes everything and the token stops working.
  expect((await api.delete("/api/mobile/v1/account", { data: { confirm: "DELETE", password: "wrong-password-123" } })).status()).toBe(401);
  const del = await api.delete("/api/mobile/v1/account", { data: { confirm: "DELETE", password: PASSWORD } });
  expect(del.status(), await del.text()).toBe(200);
  expect((await api.get("/api/mobile/v1/me")).status()).toBe(401);
  await api.dispose(); await other.api.dispose();
});
