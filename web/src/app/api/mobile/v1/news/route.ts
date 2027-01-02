import { fail, mobile, ok } from "@/server/mobile/http";
import { latestHeadlines } from "@/server/news/service";
import { requireFeature } from "@/server/entitlements";

export const dynamic = "force-dynamic";

/** Real-time headlines (Premium), newest first, never older than 72 hours. */
export const GET = mobile(async ({ userId }) => {
  const gate = await requireFeature(userId, "news.basic");
  if (!gate.ok) return fail(402, gate.error, "upgrade_required");
  const r = await latestHeadlines(40);
  return r.ok ? ok({ vendor: r.vendor, fetchedAt: r.fetchedAt, items: r.data }) : fail(r.reason === "not-configured" ? 503 : 502, r.message, r.reason);
}, { rate: ["news", 30, 60_000] });
