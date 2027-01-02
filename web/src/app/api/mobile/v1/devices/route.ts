import { eq } from "drizzle-orm";
import { z } from "zod";
import { body, mobile, ok } from "@/server/mobile/http";
import { db, schema } from "@/server/db";
import { PUSH_CATEGORIES } from "@/server/push/notify";

export const dynamic = "force-dynamic";

const reg = z.object({ token: z.string().regex(/^[0-9a-f]{64,200}$/i, "Invalid device token."), environment: z.enum(["production", "sandbox"]), appVersion: z.string().max(20).optional(), locale: z.string().max(20).optional(), timezone: z.string().max(64).optional() });

/**
 * Registers this iPhone for push after the person allowed notifications in iOS. The first registration turns on the
 * default categories (account and market alerts); each can be switched off in Settings › Notifications.
 */
export const POST = mobile(async ({ userId }, req) => {
  const b = await body(req, reg);
  if (!b.ok) return b.res;
  const token = b.data.token.toLowerCase();
  const v = { userId, environment: b.data.environment, appVersion: b.data.appVersion ?? null, locale: b.data.locale ?? null, timezone: b.data.timezone ?? null, lastFailureAt: null };
  await db.insert(schema.pushDevice).values({ token, ...v }).onConflictDoUpdate({ target: schema.pushDevice.token, set: v });
  for (const c of PUSH_CATEGORIES.filter((c) => c.defaultOn)) await db.insert(schema.notificationPref).values({ userId, category: c.id, push: true }).onConflictDoNothing();
  return ok({ ok: true });
}, { member: false, rate: ["device", 20, 3600_000] });

/** Signing out removes this device, so a shared phone never receives the previous person's alerts. */
export const DELETE = mobile(async ({ userId }, req) => {
  const token = (new URL(req.url).searchParams.get("token") ?? "").toLowerCase();
  const rows = await db.select().from(schema.pushDevice).where(eq(schema.pushDevice.token, token));
  if (rows[0]?.userId === userId) await db.delete(schema.pushDevice).where(eq(schema.pushDevice.token, token));
  return ok({ ok: true });
}, { member: false });
