import "server-only";
import { connect, type ClientHttp2Session } from "node:http2";
import { eq, inArray } from "drizzle-orm";
import { db, schema } from "../db";
import { es256Jwt, p8Key } from "../mobile/es256";
import { APP_BUNDLE_ID } from "../appstore/products";

/**
 * Apple Push Notification service over HTTP/2 with a token-based (.p8) provider key:
 * APNS_KEY_ID, APNS_TEAM_ID (or APPLE_TEAM_ID), APNS_PRIVATE_KEY. Push is opt-in on the device and per category in
 * notification_pref; nothing is sent to a user who has not allowed it.
 */
export const apnsConfigured = (env = process.env) => Boolean(env.APNS_KEY_ID && (env.APNS_TEAM_ID || env.APPLE_TEAM_ID) && env.APNS_PRIVATE_KEY);

let cached: { jwt: string; at: number } | null = null;
function providerToken(now = Date.now()) {
  // Apple accepts a provider token for up to an hour and asks not to refresh more than every 20 minutes.
  if (cached && now - cached.at < 40 * 60_000) return cached.jwt;
  const jwt = es256Jwt({ kid: process.env.APNS_KEY_ID }, { iss: process.env.APNS_TEAM_ID || process.env.APPLE_TEAM_ID, iat: Math.floor(now / 1000) }, p8Key(process.env.APNS_PRIVATE_KEY!));
  cached = { jwt, at: now };
  return jwt;
}

export interface PushMessage { title: string; body: string; category: string; href?: string; threadId?: string }

function send(client: ClientHttp2Session, token: string, msg: PushMessage): Promise<{ status: number; reason?: string }> {
  return new Promise((resolve) => {
    const payload = JSON.stringify({ aps: { alert: { title: msg.title, body: msg.body }, sound: "default", "thread-id": msg.threadId ?? msg.category }, category: msg.category, href: msg.href ?? null });
    const req = client.request({ ":method": "POST", ":path": `/3/device/${token}`, authorization: `bearer ${providerToken()}`, "apns-topic": APP_BUNDLE_ID(), "apns-push-type": "alert", "apns-priority": "10", "content-type": "application/json" });
    let data = "";
    let status = 0;
    req.on("response", (h) => { status = Number(h[":status"]); });
    req.on("data", (c) => { data += c; });
    req.on("end", () => { let reason: string | undefined; try { reason = JSON.parse(data).reason; } catch { /* empty body on success */ } resolve({ status, reason }); });
    req.on("error", () => resolve({ status: 0, reason: "network" }));
    req.setTimeout(10_000, () => { req.close(); resolve({ status: 0, reason: "timeout" }); });
    req.end(payload);
  });
}

/** Sends one alert to every registered device of the user whose push preference for the category is on. */
export async function pushToUser(userId: string, msg: PushMessage): Promise<{ sent: number; failed: number; skipped?: string }> {
  if (!apnsConfigured()) return { sent: 0, failed: 0, skipped: "not-configured" };
  const prefs = await db.select().from(schema.notificationPref).where(eq(schema.notificationPref.userId, userId));
  const p = prefs.find((x) => x.category === msg.category);
  if (!p || !p.push || p.frequency === "off") return { sent: 0, failed: 0, skipped: "preference" };
  const devices = await db.select().from(schema.pushDevice).where(eq(schema.pushDevice.userId, userId));
  if (!devices.length) return { sent: 0, failed: 0, skipped: "no-devices" };
  let sent = 0, failed = 0;
  const dead: string[] = [];
  for (const env of ["production", "sandbox"] as const) {
    const list = devices.filter((d) => d.environment === env);
    if (!list.length) continue;
    const client = connect(env === "production" ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com");
    client.on("error", () => {});
    try {
      for (const d of list) {
        const r = await send(client, d.token, msg);
        if (r.status === 200) sent++;
        else { failed++; if (r.status === 410 || r.reason === "BadDeviceToken" || r.reason === "Unregistered") dead.push(d.token); }
      }
    } finally { client.close(); }
  }
  if (dead.length) await db.delete(schema.pushDevice).where(inArray(schema.pushDevice.token, dead));
  return { sent, failed };
}
