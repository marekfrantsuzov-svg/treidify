import "server-only";
import { createHmac } from "node:crypto";
import { and, eq, ne } from "drizzle-orm";
import { audit } from "../audit";
import { notifyUser } from "../push/notify";
import { db, schema } from "../db";
import { APP_BUNDLE_ID, productById } from "./products";
import { deriveState, type RenewalPayload, type TransactionPayload } from "./status";
import { SignedDataError, verifySignedData, type VerifyOptions } from "./verify";

/**
 * StoreKit 2 / App Store Server Notifications V2 → the shared access system. A verified App Store subscription is
 * stored in app_store_subscription and read by membership/access.ts next to Stripe and manual grants, so the website
 * and the app always agree on what a person can use.
 */

/**
 * The appAccountToken the app attaches to every purchase: a UUID derived from the user id with a server secret, so a
 * purchase can be tied back to the Treidify account that made it and nobody can guess another user's token.
 */
export function appAccountToken(userId: string, secret = process.env.BETTER_AUTH_SECRET ?? "treidify-dev") {
  const h = createHmac("sha256", secret).update(`appstore:${userId}`).digest("hex");
  // RFC 4122 layout, version 5 / variant bits set so StoreKit accepts it as a UUID.
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-5${h.slice(13, 16)}-${((parseInt(h[16]!, 16) & 0x3) | 0x8).toString(16)}${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

const allowSandbox = () => process.env.APPLE_IAP_ALLOW_SANDBOX !== "0";

export type ApplyResult =
  | { ok: true; originalTransactionId: string; status: string; plan: string; expiresAt: string | null }
  | { ok: false; status: 400 | 409 | 422; error: string; code: string };

function checkTransaction(t: TransactionPayload): ApplyResult | null {
  if (t.bundleId !== APP_BUNDLE_ID()) return { ok: false, status: 422, error: "This purchase belongs to a different app.", code: "wrong_bundle" };
  if (t.environment && t.environment !== "Production" && !allowSandbox()) return { ok: false, status: 422, error: "Sandbox purchases are not accepted here.", code: "sandbox" };
  if (!productById(t.productId)) return { ok: false, status: 422, error: "Unknown subscription product.", code: "unknown_product" };
  return null;
}

async function upsert(userId: string, t: TransactionPayload, r: RenewalPayload | null, notif: { status: number | null; type?: string } = { status: null }) {
  const product = productById(t.productId)!;
  const s = deriveState(t, r, notif.status);
  const values = {
    userId, productId: t.productId, plan: product.plan, interval: product.interval, environment: t.environment ?? "Production",
    status: s.status, latestTransactionId: t.transactionId, expiresAt: s.expiresAt, autoRenew: s.autoRenew, inTrial: s.inTrial,
    revokedAt: t.revocationDate ? new Date(t.revocationDate) : null, ...(notif.type ? { lastNotificationType: notif.type } : {}),
  };
  await db.insert(schema.appStoreSubscription).values({ originalTransactionId: t.originalTransactionId, ...values })
    .onConflictDoUpdate({ target: schema.appStoreSubscription.originalTransactionId, set: values });
  return { product, state: s };
}

/**
 * Called by the app after a purchase, on Restore Purchases, and whenever StoreKit reports a transaction update.
 * The first Treidify account to present an original transaction owns it; another account gets 409, so one Apple
 * subscription can never unlock two Treidify accounts.
 */
export async function applySignedTransaction(userId: string, signedTransaction: string, signedRenewalInfo?: string | null, opts?: VerifyOptions): Promise<ApplyResult> {
  let t: TransactionPayload, r: RenewalPayload | null = null;
  try {
    t = verifySignedData<TransactionPayload>(signedTransaction, opts);
    if (signedRenewalInfo) r = verifySignedData<RenewalPayload>(signedRenewalInfo, opts);
  } catch (e) {
    return { ok: false, status: 400, error: e instanceof SignedDataError ? `The purchase could not be verified: ${e.message}` : "The purchase could not be verified.", code: "unverified" };
  }
  const bad = checkTransaction(t);
  if (bad) return bad;
  if (r && r.originalTransactionId && r.originalTransactionId !== t.originalTransactionId) r = null;
  const expected = appAccountToken(userId);
  if (t.appAccountToken && t.appAccountToken.toLowerCase() !== expected) {
    return { ok: false, status: 409, error: "This App Store subscription was bought while signed in to a different Treidify account. Sign in to that account to use it.", code: "other_account" };
  }
  const [bound] = await db.select({ userId: schema.appStoreSubscription.userId }).from(schema.appStoreSubscription).where(eq(schema.appStoreSubscription.originalTransactionId, t.originalTransactionId));
  if (bound && bound.userId !== userId) {
    return { ok: false, status: 409, error: "This App Store subscription is already linked to another Treidify account. Sign in to that account to use it.", code: "other_account" };
  }
  const { product, state } = await upsert(userId, t, r);
  if (!bound) await audit("billing.appstore.linked", { actorId: userId, targetType: "app_store_subscription", targetId: t.originalTransactionId, meta: { productId: t.productId, environment: t.environment } });
  return { ok: true, originalTransactionId: t.originalTransactionId, status: state.status, plan: product.plan, expiresAt: state.expiresAt?.toISOString() ?? null };
}

interface NotificationPayload {
  notificationType: string;
  subtype?: string;
  notificationUUID: string;
  data?: { bundleId?: string; environment?: string; signedTransactionInfo?: string; signedRenewalInfo?: string; status?: number };
}

/**
 * App Store Server Notifications V2 (POST { signedPayload }). Verified, de-duplicated by notificationUUID, then
 * applied to the subscription bound to its original transaction. A notification for a subscription no Treidify
 * account has claimed yet is recorded and skipped; the app claims it on its next launch.
 */
export async function handleNotification(signedPayload: string, opts?: VerifyOptions): Promise<{ ok: boolean; status: number; result: string }> {
  let n: NotificationPayload;
  try { n = verifySignedData<NotificationPayload>(signedPayload, opts); } catch { return { ok: false, status: 400, result: "unverified" }; }
  if (n.data?.bundleId && n.data.bundleId !== APP_BUNDLE_ID()) return { ok: true, status: 200, result: "other-bundle" };
  const inserted = await db.insert(schema.appStoreNotification).values({ notificationUuid: n.notificationUUID, type: n.notificationType, subtype: n.subtype ?? null, environment: n.data?.environment ?? null })
    .onConflictDoNothing().returning({ id: schema.appStoreNotification.notificationUuid });
  if (!inserted.length) return { ok: true, status: 200, result: "duplicate" };
  if (n.notificationType === "TEST" || !n.data?.signedTransactionInfo) return { ok: true, status: 200, result: "no-transaction" };

  let t: TransactionPayload, r: RenewalPayload | null = null;
  try {
    t = verifySignedData<TransactionPayload>(n.data.signedTransactionInfo, opts);
    if (n.data.signedRenewalInfo) r = verifySignedData<RenewalPayload>(n.data.signedRenewalInfo, opts);
  } catch { return { ok: false, status: 400, result: "unverified-transaction" }; }
  await db.update(schema.appStoreNotification).set({ originalTransactionId: t.originalTransactionId }).where(eq(schema.appStoreNotification.notificationUuid, n.notificationUUID));
  if (checkTransaction(t)) return { ok: true, status: 200, result: "ignored-transaction" };

  const [bound] = await db.select({ userId: schema.appStoreSubscription.userId }).from(schema.appStoreSubscription).where(eq(schema.appStoreSubscription.originalTransactionId, t.originalTransactionId));
  if (!bound) return { ok: true, status: 200, result: "unclaimed" };
  const refund = n.notificationType === "REFUND" || n.notificationType === "REVOKE";
  const { state } = await upsert(bound.userId, refund && !t.revocationDate ? { ...t, revocationDate: Date.now() } : t, r, { status: n.data.status ?? null, type: n.subtype ? `${n.notificationType}:${n.subtype}` : n.notificationType });
  if (n.notificationType === "REFUND") await db.update(schema.appStoreSubscription).set({ status: "refunded" }).where(eq(schema.appStoreSubscription.originalTransactionId, t.originalTransactionId));
  const notice = state.status === "grace" || state.status === "billing_retry" ? { title: "Payment problem with your subscription", body: "Apple couldn’t renew your Treidify subscription. Update your payment method in the App Store to keep access." }
    : n.notificationType === "EXPIRED" ? { title: "Your Treidify subscription ended", body: "Your App Store subscription has expired. You can resubscribe any time in Settings › Plan." }
    : n.notificationType === "REFUND" ? { title: "Subscription refunded", body: "Apple refunded your Treidify subscription, so paid features are now off." } : null;
  if (notice) await notifyUser(bound.userId, { category: "billing", ...notice, href: "/app/settings/plan" });
  await audit("billing.appstore.notification", { actorId: bound.userId, targetType: "app_store_subscription", targetId: t.originalTransactionId, meta: { type: n.notificationType, subtype: n.subtype, status: state.status } });
  return { ok: true, status: 200, result: state.status };
}

/** The person's App Store subscriptions, newest first (for Settings › Plan in the app and on the web). */
export async function appStoreSubscriptions(userId: string) {
  return db.select().from(schema.appStoreSubscription).where(eq(schema.appStoreSubscription.userId, userId)).catch(() => []);
}

/** True when another active paid channel exists, used to stop a second subscription being bought by mistake. */
export async function hasActiveAppStore(userId: string, now = new Date()) {
  const rows = await db.select().from(schema.appStoreSubscription).where(and(eq(schema.appStoreSubscription.userId, userId), ne(schema.appStoreSubscription.status, "expired"))).catch(() => []);
  return rows.some((r) => (r.status === "active" || r.status === "grace") && !!r.expiresAt && r.expiresAt > now);
}
