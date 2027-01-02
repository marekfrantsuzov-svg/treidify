import type { BillingInterval, PaidPlanId } from "@/config/plans";

/**
 * App Store product ids for the four auto-renewable subscriptions (one subscription group, "Treidify"). They can be
 * overridden by env if App Store Connect uses different ids. Prices live in App Store Connect only, never in code.
 */
export const APP_BUNDLE_ID = () => process.env.APPLE_APP_BUNDLE_ID || "com.treidify.app";

const DEFAULTS: Record<PaidPlanId, Record<BillingInterval, string>> = {
  essential: { monthly: "com.treidify.app.essential.monthly", annual: "com.treidify.app.essential.annual" },
  premium: { monthly: "com.treidify.app.premium.monthly", annual: "com.treidify.app.premium.annual" },
};
const ENV: Record<PaidPlanId, Record<BillingInterval, string>> = {
  essential: { monthly: "APPLE_IAP_ESSENTIAL_MONTHLY", annual: "APPLE_IAP_ESSENTIAL_ANNUAL" },
  premium: { monthly: "APPLE_IAP_PREMIUM_MONTHLY", annual: "APPLE_IAP_PREMIUM_ANNUAL" },
};

export interface AppStoreProduct { id: string; plan: PaidPlanId; interval: BillingInterval }

export function appStoreProducts(env: Record<string, string | undefined> = process.env): AppStoreProduct[] {
  const out: AppStoreProduct[] = [];
  for (const plan of ["essential", "premium"] as const) for (const interval of ["monthly", "annual"] as const) {
    if (env.APPLE_IAP_DISABLE_ANNUAL === "1" && interval === "annual") continue;
    out.push({ id: env[ENV[plan][interval]] || DEFAULTS[plan][interval], plan, interval });
  }
  return out;
}

export const productById = (id: string, env: Record<string, string | undefined> = process.env) => appStoreProducts(env).find((p) => p.id === id) ?? null;
