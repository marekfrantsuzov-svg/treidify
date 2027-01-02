import { eq } from "drizzle-orm";
import { z } from "zod";
import { body, fail, mobile, ok } from "@/server/mobile/http";
import { db, schema } from "@/server/db";
import { getPlanState } from "@/server/entitlements";
import { planById } from "@/config/plans";
import { enabledProviders } from "@/server/auth";
import { providerStatus } from "@/server/providers";
import { API_VERSION } from "@/server/mobile/dto";
import { isStaff } from "@/server/membership/access";

export const dynamic = "force-dynamic";

/** Who is signed in, their access and plan, and which services are live. Open to any signed-in user. */
export const GET = mobile(async ({ session, userId, access }) => {
  const [p] = await db.select().from(schema.profile).where(eq(schema.profile.userId, userId));
  const linked = await db.select({ providerId: schema.account.providerId }).from(schema.account).where(eq(schema.account.userId, userId));
  const plan = await getPlanState(userId);
  return ok({
    apiVersion: API_VERSION,
    user: { id: session.user.id, name: session.user.name, email: session.user.email, emailVerified: session.user.emailVerified, username: (session.user as { username?: string | null }).username ?? null, image: session.user.image ?? null, twoFactorEnabled: Boolean((session.user as { twoFactorEnabled?: boolean | null }).twoFactorEnabled), createdAt: session.user.createdAt },
    profile: p ? { timezone: p.timezone, experience: p.experience, instruments: p.instruments, country: p.country, bio: p.bio, onboarded: !!p.onboardedAt, riskAcknowledgedAt: p.riskAcknowledgedAt, aiConsent: !!p.aiConsentAt, avatar: p.avatar } : null,
    access: { allowed: access.allowed, state: access.state, source: access.source, plan: access.plan, endsAt: access.endsAt, owner: access.owner, staff: isStaff(access) },
    plan: { id: plan.plan, name: planById(plan.plan).name, source: plan.source, trialEndsAt: plan.trialEndsAt, accessEndsAt: plan.accessEndsAt ?? null, features: planById(plan.plan).features, accounts: planById(plan.plan).accounts },
    signInMethods: [...new Set(linked.map((l) => l.providerId))],
    services: { ...providerStatus(), signIn: { email: true, ...enabledProviders } },
  });
}, { member: false });

const patch = z.object({
  name: z.string().trim().min(1).max(60).optional(),
  timezone: z.string().min(1).max(64).refine((tz) => { try { new Intl.DateTimeFormat("en", { timeZone: tz }); return true; } catch { return false; } }, "Unknown time zone.").optional(),
  experience: z.enum(["beginner", "intermediate", "advanced", "professional"]).optional(),
  instruments: z.array(z.string().max(12)).max(12).optional(),
  riskAcknowledged: z.literal(true).optional(),
  aiConsent: z.boolean().optional(),
});

/** Profile, onboarding answers and consent from the app. Acknowledging the risk disclosure completes onboarding. */
export const PATCH = mobile(async ({ userId }, req) => {
  const b = await body(req, patch);
  if (!b.ok) return b.res;
  const d = b.data, now = new Date();
  if (d.name) await db.update(schema.user).set({ name: d.name }).where(eq(schema.user.id, userId));
  const [p] = await db.select().from(schema.profile).where(eq(schema.profile.userId, userId));
  if (!p) return fail(404, "Profile not found.", "not_found");
  await db.update(schema.profile).set({
    ...(d.timezone ? { timezone: d.timezone } : {}), ...(d.experience ? { experience: d.experience } : {}), ...(d.instruments ? { instruments: d.instruments } : {}),
    ...(d.riskAcknowledged ? { riskAcknowledgedAt: p.riskAcknowledgedAt ?? now, onboardedAt: p.onboardedAt ?? now } : {}),
    ...(d.aiConsent !== undefined ? { aiConsentAt: d.aiConsent ? (p.aiConsentAt ?? now) : null } : {}),
  }).where(eq(schema.profile.userId, userId));
  return ok({ ok: true });
}, { member: false, rate: ["profile", 30, 60_000] });
