import { and, count, eq } from "drizzle-orm";
import { z } from "zod";
import { body, fail, mobile, ok } from "@/server/mobile/http";
import { db, schema } from "@/server/db";
import { AUTO_HIDE_REPORTS, REPORT_REASONS } from "@/lib/community/moderation";
import { audit } from "@/server/audit";
import { boundOwnerId } from "@/server/owner-binding";

export const dynamic = "force-dynamic";

const input = z.object({ targetType: z.enum(["post", "comment", "user"]), targetId: z.string().min(1).max(64), reason: z.enum(REPORT_REASONS), details: z.string().max(1000).optional() });

/**
 * Report a post, reply or person. Reports land in the moderation queue (reviewed within 24 hours); after
 * AUTO_HIDE_REPORTS distinct reports a post or reply is hidden until a moderator decides.
 */
export const POST = mobile(async ({ userId }, req) => {
  const b = await body(req, input);
  if (!b.ok) return b.res;
  const { targetType, targetId, reason, details } = b.data;
  const [dupe] = await db.select({ id: schema.report.id }).from(schema.report).where(and(eq(schema.report.reporterId, userId), eq(schema.report.targetType, targetType), eq(schema.report.targetId, targetId)));
  if (!dupe) await db.insert(schema.report).values({ reporterId: userId, targetType, targetId, reason, details: details ?? null });
  if (targetType !== "user") {
    const [row] = await db.select({ n: count() }).from(schema.report).where(and(eq(schema.report.targetType, targetType), eq(schema.report.targetId, targetId), eq(schema.report.status, "open")));
    const n = row?.n ?? 0;
    if (n >= AUTO_HIDE_REPORTS) {
      const table = targetType === "post" ? schema.post : schema.comment;
      await db.update(table).set({ status: "hidden" }).where(eq(table.id, targetId));
      await db.insert(schema.moderationAction).values({ targetType, targetId, action: "hide", reason: `Auto-hidden after ${n} reports`, automated: true });
    }
  }
  const owner = await boundOwnerId().catch(() => null);
  if (owner && !dupe) await db.insert(schema.notification).values({ userId: owner, category: "moderation", title: "New community report", body: `${targetType} reported for ${reason}.`, href: "/app/community" });
  await audit("community.report", { actorId: userId, targetType, targetId, meta: { reason } });
  return ok({ ok: true, message: "Thanks. Our team reviews reports within 24 hours." });
}, { rate: ["report", 20, 3600_000] });
