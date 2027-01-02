import { and, desc, eq, inArray } from "drizzle-orm";
import { z } from "zod";
import { body, fail, fromAction, mobile, ok } from "@/server/mobile/http";
import { accountOverview } from "@/server/account-data";
import { COACH_PERIOD_DAYS, COACH_PERIOD_LABEL, coachObservations, performanceMetrics, type CoachPeriod } from "@/lib/analytics";
import { accountDTO } from "@/server/mobile/dto";
import { db, schema } from "@/server/db";
import { hasFeature } from "@/server/entitlements";
import { aiStatus } from "@/server/ai/claude";
import { generateCoachReview } from "@/server/actions/coach";

export const dynamic = "force-dynamic";
export const maxDuration = 60;
const PERIODS: CoachPeriod[] = ["daily", "weekly", "monthly"];

/** AI Coach: period statistics, rule-based observations (always available) and saved AI reviews (Premium). */
export const GET = mobile(async ({ userId }, req) => {
  const o = await accountOverview(userId, new URL(req.url).searchParams.get("account") ?? undefined);
  const [premium, [p]] = await Promise.all([hasFeature(userId, "coach"), db.select({ c: schema.profile.aiConsentAt }).from(schema.profile).where(eq(schema.profile.userId, userId))]);
  if (!o) return ok({ account: null, premium, aiAvailable: aiStatus().configured, aiConsent: !!p?.c, periods: [], observations: [], reviews: [] });
  const nowS = Date.now() / 1000;
  const reports = premium ? await db.select().from(schema.aiReport).where(and(eq(schema.aiReport.userId, userId), inArray(schema.aiReport.kind, PERIODS))).orderBy(desc(schema.aiReport.createdAt)).limit(30) : [];
  return ok({
    account: accountDTO(o.account), premium, aiAvailable: aiStatus().configured, aiConsent: !!p?.c,
    periods: PERIODS.map((id) => { const m = performanceMetrics(o.trades.filter((t) => t.closeTime >= nowS - COACH_PERIOD_DAYS[id] * 86_400)); return { id, label: COACH_PERIOD_LABEL[id], trades: m.tradeCount, net: m.netProfit, winRate: m.winRate, profitFactor: m.profitFactor }; }),
    observations: coachObservations(o.trades),
    reviews: reports.filter((r) => (r.input as { accountId?: string }).accountId === o.account.id).map((r) => ({ id: r.id, period: r.kind, createdAt: r.createdAt.toISOString(), review: r.output, facts: (r.input as { facts?: string }).facts ?? null, model: r.model })),
  });
}, { rate: ["coach", 30, 60_000] });

const gen = z.object({ period: z.enum(["daily", "weekly", "monthly"]), accountId: z.string().uuid().optional() });

/** Generates an AI review from the computed facts of the user's own trades (Premium, needs AI consent). */
export const POST = mobile(async ({ userId }, req) => {
  const b = await body(req, gen);
  if (!b.ok) return b.res;
  const [p] = await db.select({ c: schema.profile.aiConsentAt }).from(schema.profile).where(eq(schema.profile.userId, userId));
  if (!p?.c) return fail(412, "Allow AI features in Settings first.", "ai_consent_required");
  return fromAction(await generateCoachReview(b.data.period, b.data.accountId));
}, { rate: ["coach-gen", 10, 3600_000] });
