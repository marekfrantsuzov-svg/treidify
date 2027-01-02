import { and, desc, eq, isNull } from "drizzle-orm";
import { z } from "zod";
import { body, mobile, ok } from "@/server/mobile/http";
import { db, schema } from "@/server/db";
import { PUSH_CATEGORIES } from "@/server/push/notify";

export const dynamic = "force-dynamic";

/** In-app notifications and per-category push preferences. */
export const GET = mobile(async ({ userId }) => {
  const [items, prefs] = await Promise.all([
    db.select().from(schema.notification).where(eq(schema.notification.userId, userId)).orderBy(desc(schema.notification.createdAt)).limit(100),
    db.select().from(schema.notificationPref).where(eq(schema.notificationPref.userId, userId)),
  ]);
  return ok({
    items: items.map((n) => ({ id: n.id, category: n.category, title: n.title, body: n.body, href: n.href, read: !!n.readAt, createdAt: n.createdAt.toISOString() })),
    prefs: PUSH_CATEGORIES.map((c) => ({ ...c, push: prefs.find((p) => p.category === c.id)?.push ?? false })),
  });
}, { member: false });

const update = z.object({ markAllRead: z.boolean().optional(), prefs: z.array(z.object({ id: z.string().max(32), push: z.boolean() })).max(20).optional() });

export const POST = mobile(async ({ userId }, req) => {
  const b = await body(req, update);
  if (!b.ok) return b.res;
  if (b.data.markAllRead) await db.update(schema.notification).set({ readAt: new Date() }).where(and(eq(schema.notification.userId, userId), isNull(schema.notification.readAt)));
  for (const p of b.data.prefs ?? []) {
    if (!PUSH_CATEGORIES.some((c) => c.id === p.id)) continue;
    await db.insert(schema.notificationPref).values({ userId, category: p.id, push: p.push }).onConflictDoUpdate({ target: [schema.notificationPref.userId, schema.notificationPref.category], set: { push: p.push } });
  }
  return ok({ ok: true });
}, { member: false, rate: ["notif", 30, 60_000] });
