import { desc, eq } from "drizzle-orm";
import { mobile, ok } from "@/server/mobile/http";
import { db, schema } from "@/server/db";
import { getPlanState } from "@/server/entitlements";
import { planById } from "@/config/plans";
import { appStoreProducts } from "@/server/appstore/products";
import { appAccountToken, appStoreSubscriptions } from "@/server/appstore/service";

export const dynamic = "force-dynamic";

/**
 * Subscription state for Settings › Plan and the paywall. One access system for web and app: a Stripe subscription
 * bought on treidify.com and an App Store subscription bought in the app both unlock the same plan. The app offers
 * purchase only when no other paid subscription is active, so nobody pays twice.
 */
export const GET = mobile(async ({ userId, access }) => {
  const [plan, [stripe], apple] = await Promise.all([
    getPlanState(userId),
    db.select().from(schema.subscription).where(eq(schema.subscription.userId, userId)).orderBy(desc(schema.subscription.updatedAt)).limit(1),
    appStoreSubscriptions(userId),
  ]);
  const stripeActive = !!stripe && ["active", "trialing", "past_due"].includes(stripe.status);
  const appleActive = apple.some((a) => (a.status === "active" || a.status === "grace") && !!a.expiresAt && a.expiresAt > new Date());
  const openToPublic = process.env.TREIDIFY_PUBLIC_SUBSCRIPTIONS === "1";
  return ok({
    plan: { id: plan.plan, name: planById(plan.plan).name, source: plan.source, trialEndsAt: plan.trialEndsAt, accessEndsAt: plan.accessEndsAt ?? null },
    web: stripe ? { status: stripe.status, plan: stripe.tier, interval: stripe.interval, currentPeriodEnd: stripe.currentPeriodEnd, cancelAtPeriodEnd: stripe.cancelAtPeriodEnd, active: stripeActive } : null,
    appStore: apple.map((a) => ({ productId: a.productId, plan: a.plan, interval: a.interval, status: a.status, expiresAt: a.expiresAt, autoRenew: a.autoRenew, inTrial: a.inTrial, environment: a.environment })),
    products: appStoreProducts().map((p) => ({ ...p, features: planById(p.plan).highlights })),
    appAccountToken: appAccountToken(userId),
    canPurchase: !stripeActive && (openToPublic || access.owner || access.status === "approved" || appleActive),
    purchaseBlockedReason: stripeActive ? "You already have a subscription from treidify.com. It works in the app too; manage it on the website." : !(openToPublic || access.owner || access.status === "approved" || appleActive) ? "Subscriptions open soon. Your place on the waitlist is saved." : null,
    manageWebUrl: "https://app.treidify.com/app/settings/plan",
  });
}, { member: false });
