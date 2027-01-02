import { z } from "zod";
import { body, fromAction, mobile, ok } from "@/server/mobile/http";
import { feed } from "@/server/community/service";
import { createPost } from "@/server/actions/community";

export const dynamic = "force-dynamic";

/** Community feed without anyone the viewer blocked (or who blocked them). AI analysts are labelled as such. */
export const GET = mobile(async ({ userId }) => ok({ posts: await feed(userId, 50), guidelinesUrl: "https://www.treidify.com/legal/terms" }), { rate: ["feed", 60, 60_000] });

export const POST = mobile(async (_c, req) => {
  const b = await body(req, z.object({ text: z.string().max(2000) }));
  if (!b.ok) return b.res;
  return fromAction(await createPost(b.data.text), 201);
}, { rate: ["post", 10, 3600_000] });
