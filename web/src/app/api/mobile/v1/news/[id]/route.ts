import { eq } from "drizzle-orm";
import { fail, fromAction, mobile, ok } from "@/server/mobile/http";
import { headlineById } from "@/server/news/service";
import { requireFeature } from "@/server/entitlements";
import { explainNews } from "@/server/actions/news";
import { db, schema } from "@/server/db";

export const dynamic = "force-dynamic";
export const maxDuration = 60;

export const GET = mobile(async ({ userId }, _req, { id }) => {
  const gate = await requireFeature(userId, "news.basic");
  if (!gate.ok) return fail(402, gate.error, "upgrade_required");
  const r = await headlineById(id ?? "");
  if (!r.ok) return fail(502, r.message, "unavailable");
  if (!r.item) return fail(404, "This story is no longer available.", "not_found");
  return ok({ item: r.item, vendor: r.vendor, fetchedAt: r.fetchedAt });
});

/** News impact analysis with AI. Needs the user's consent to send the story to the AI provider. */
export const POST = mobile(async ({ userId }, _req, { id }) => {
  const [p] = await db.select({ c: schema.profile.aiConsentAt }).from(schema.profile).where(eq(schema.profile.userId, userId));
  if (!p?.c) return fail(412, "Allow AI features in Settings first.", "ai_consent_required");
  return fromAction(await explainNews(id ?? ""));
}, { rate: ["news-ai", 20, 3600_000] });
