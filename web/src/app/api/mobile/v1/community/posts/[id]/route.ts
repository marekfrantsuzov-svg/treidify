import { and, eq } from "drizzle-orm";
import { z } from "zod";
import { body, fail, fromAction, mobile, ok } from "@/server/mobile/http";
import { addComment, toggleLike } from "@/server/actions/community";
import { db, schema } from "@/server/db";

export const dynamic = "force-dynamic";
const Id = z.string().uuid();

/** { action: "like" } toggles a like; { action: "comment", text } replies. */
export const POST = mobile(async (_c, req, { id }) => {
  if (!Id.safeParse(id).success) return fail(404, "Post not found.", "not_found");
  const b = await body(req, z.discriminatedUnion("action", [z.object({ action: z.literal("like") }), z.object({ action: z.literal("comment"), text: z.string().max(2000) })]));
  if (!b.ok) return b.res;
  return fromAction(b.data.action === "like" ? await toggleLike(id!) : await addComment(id!, b.data.text));
}, { rate: ["post-act", 60, 60_000] });

/** Deletes one of the viewer's own posts. */
export const DELETE = mobile(async ({ userId }, _req, { id }) => {
  if (!Id.safeParse(id).success) return fail(404, "Post not found.", "not_found");
  const r = await db.update(schema.post).set({ status: "removed" }).where(and(eq(schema.post.id, id!), eq(schema.post.authorId, userId))).returning({ id: schema.post.id });
  return r.length ? ok({ ok: true }) : fail(404, "Post not found.", "not_found");
});
