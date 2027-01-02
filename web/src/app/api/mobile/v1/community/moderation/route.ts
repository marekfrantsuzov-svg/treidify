import { desc, eq, inArray } from "drizzle-orm";
import { z } from "zod";
import { body, fail, mobile, ok } from "@/server/mobile/http";
import { db, schema } from "@/server/db";
import { isStaff } from "@/server/membership/access";
import { audit } from "@/server/audit";

export const dynamic = "force-dynamic";

/** Moderation queue for the owner and admins: open reports with the reported text. */
export const GET = mobile(async ({ access }) => {
  if (!isStaff(access)) return fail(403, "Not allowed.", "forbidden");
  const reports = await db.select().from(schema.report).where(eq(schema.report.status, "open")).orderBy(desc(schema.report.createdAt)).limit(100);
  const postIds = reports.filter((r) => r.targetType === "post").map((r) => r.targetId).filter((x) => /^[0-9a-f-]{36}$/.test(x));
  const commentIds = reports.filter((r) => r.targetType === "comment").map((r) => r.targetId).filter((x) => /^[0-9a-f-]{36}$/.test(x));
  const [posts, comments] = await Promise.all([
    postIds.length ? db.select({ id: schema.post.id, body: schema.post.body, status: schema.post.status, authorId: schema.post.authorId }).from(schema.post).where(inArray(schema.post.id, postIds)) : [],
    commentIds.length ? db.select({ id: schema.comment.id, body: schema.comment.body, status: schema.comment.status, authorId: schema.comment.authorId }).from(schema.comment).where(inArray(schema.comment.id, commentIds)) : [],
  ]);
  const content = new Map([...posts, ...comments].map((c) => [c.id, c]));
  return ok({ reports: reports.map((r) => ({ id: r.id, targetType: r.targetType, targetId: r.targetId, reason: r.reason, details: r.details, createdAt: r.createdAt.toISOString(), content: content.get(r.targetId) ?? null })) });
});

const decide = z.object({ reportId: z.string().uuid(), action: z.enum(["remove", "restore", "dismiss"]) });

export const POST = mobile(async ({ userId, access }, req) => {
  if (!isStaff(access)) return fail(403, "Not allowed.", "forbidden");
  const b = await body(req, decide);
  if (!b.ok) return b.res;
  const [r] = await db.select().from(schema.report).where(eq(schema.report.id, b.data.reportId));
  if (!r) return fail(404, "Report not found.", "not_found");
  if (b.data.action !== "dismiss" && (r.targetType === "post" || r.targetType === "comment")) {
    const table = r.targetType === "post" ? schema.post : schema.comment;
    await db.update(table).set({ status: b.data.action === "remove" ? "removed" : "visible" }).where(eq(table.id, r.targetId));
    await db.insert(schema.moderationAction).values({ moderatorId: userId, targetType: r.targetType, targetId: r.targetId, action: b.data.action, reason: r.reason });
  }
  await db.update(schema.report).set({ status: "closed" }).where(eq(schema.report.targetId, r.targetId));
  await audit("community.moderate", { actorId: userId, targetType: r.targetType, targetId: r.targetId, meta: { action: b.data.action } });
  return ok({ ok: true });
});
