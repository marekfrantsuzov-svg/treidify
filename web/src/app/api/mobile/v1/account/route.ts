import { eq } from "drizzle-orm";
import { z } from "zod";
import { body, fail, mobile, ok } from "@/server/mobile/http";
import { auth } from "@/server/auth";
import { db, schema } from "@/server/db";
import { audit } from "@/server/audit";
import { deleteConnectedAccount } from "@/server/sync/service";
import { cancelSubscription, stripeStatus } from "@/server/billing/stripe";
import { revokeAppleAuthorization } from "@/server/apple/siwa";
import { appStoreSubscriptions } from "@/server/appstore/service";

export const dynamic = "force-dynamic";
export const maxDuration = 60;

const input = z.object({
  confirm: z.literal("DELETE"),
  /** Email accounts confirm with their password. */
  password: z.string().max(128).optional(),
  /** Sign in with Apple accounts re-confirm with Apple; the code is used to revoke Apple's tokens (Apple requirement). */
  appleAuthorizationCode: z.string().max(2000).optional(),
});

/**
 * In-app account deletion (App Store guideline 5.1.1(v)). Deletes everything immediately: MetaApi connections are
 * revoked first, a Stripe subscription is cancelled, Sign in with Apple tokens are revoked, then the user row and
 * every row that references it (profile, synced trades, journal, community content, sessions, devices) is removed.
 * Recent sign-in is required: the password for email accounts, otherwise a session less than 15 minutes old (the app
 * asks Apple and Google users to sign in again first).
 */
export const DELETE = mobile(async ({ session, userId, access }, req) => {
  const b = await body(req, input);
  if (!b.ok) return b.res;
  if (access.owner) return fail(409, "The owner account can’t be deleted from the app. Transfer ownership first.", "owner_account");

  const linked = await db.select({ providerId: schema.account.providerId, password: schema.account.password }).from(schema.account).where(eq(schema.account.userId, userId));
  const hasPassword = linked.some((l) => l.providerId === "credential" && l.password);
  const fresh = Date.now() - new Date(session.session.createdAt).getTime() < 15 * 60_000;
  if (hasPassword) {
    if (!b.data.password) return fail(401, "Enter your password to confirm.", "reauth_required");
    const ctx = await auth.$context;
    const cred = linked.find((l) => l.providerId === "credential")!;
    if (!(await ctx.password.verify({ hash: cred.password!, password: b.data.password }))) return fail(401, "That password is not correct.", "reauth_failed");
  } else if (!fresh) {
    // Apple and Google accounts re-confirm by signing in again in the app, which creates a fresh session. An Apple
    // authorization code alone is never proof of identity here: it is only used to revoke Apple's tokens.
    return fail(401, "Please sign in again to confirm, then delete your account.", "reauth_required");
  }

  const accounts = await db.select({ id: schema.tradingAccount.id, source: schema.tradingAccount.source }).from(schema.tradingAccount).where(eq(schema.tradingAccount.userId, userId));
  for (const a of accounts.filter((x) => x.source !== "sample")) {
    const r = await deleteConnectedAccount(userId, a.id);
    if (!r.ok) return fail(502, "A connected trading account could not be disconnected from the sync provider. Nothing was deleted; please try again.", "sync_revoke_failed");
  }
  if (stripeStatus().configured) {
    const subs = await db.select().from(schema.subscription).where(eq(schema.subscription.userId, userId));
    for (const s of subs) if (s.stripeSubscriptionId && ["active", "trialing", "past_due", "unpaid"].includes(s.status)) await cancelSubscription(s.stripeSubscriptionId, false).catch(() => null);
  }
  const appleRevoked = b.data.appleAuthorizationCode ? await revokeAppleAuthorization(b.data.appleAuthorizationCode) : false;
  const appleSubs = (await appStoreSubscriptions(userId)).filter((s) => s.status === "active" || s.status === "grace");
  await audit("user.deleted", { actorId: userId, targetType: "user", targetId: userId, meta: { via: "ios", tradingAccounts: accounts.length, appleRevoked } });
  await db.delete(schema.user).where(eq(schema.user.id, userId));
  return ok({ ok: true, appStoreSubscriptionActive: appleSubs.length > 0, message: appleSubs.length ? "Your account is deleted. Your App Store subscription is billed by Apple: cancel it in iPhone Settings › Apple ID › Subscriptions." : "Your account and all its data are deleted." });
}, { member: false, rate: ["delete", 5, 3600_000] });
