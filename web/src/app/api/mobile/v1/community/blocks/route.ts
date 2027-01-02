import { and, eq } from "drizzle-orm";
import { z } from "zod";
import { body, fail, mobile, ok } from "@/server/mobile/http";
import { db, schema } from "@/server/db";

export const dynamic = "force-dynamic";

export const GET = mobile(async ({ userId }) => {
  const rows = await db.select({ id: schema.user.id, name: schema.user.name, handle: schema.user.username, at: schema.userBlock.createdAt }).from(schema.userBlock)
    .innerJoin(schema.user, eq(schema.user.id, schema.userBlock.blockedId)).where(eq(schema.userBlock.blockerId, userId));
  return ok({ blocked: rows.map((r) => ({ ...r, at: r.at.toISOString() })) });
});

const target = z.object({ userId: z.string().min(1).max(64) });

/** Blocks a person: their posts and replies disappear for the blocker immediately, and vice versa. */
export const POST = mobile(async ({ userId }, req) => {
  const b = await body(req, target);
  if (!b.ok) return b.res;
  if (b.data.userId === userId) return fail(400, "You can’t block yourself.", "bad_request");
  const [u] = await db.select({ id: schema.user.id }).from(schema.user).where(eq(schema.user.id, b.data.userId));
  if (!u) return fail(404, "Person not found.", "not_found");
  await db.insert(schema.userBlock).values({ blockerId: userId, blockedId: u.id }).onConflictDoNothing();
  return ok({ ok: true, message: "Blocked. You won’t see their posts or replies." });
}, { rate: ["block", 30, 3600_000] });

export const DELETE = mobile(async ({ userId }, req) => {
  const id = new URL(req.url).searchParams.get("userId") ?? "";
  await db.delete(schema.userBlock).where(and(eq(schema.userBlock.blockerId, userId), eq(schema.userBlock.blockedId, id)));
  return ok({ ok: true });
});
