import "server-only";
import { db, schema } from "../db";
import { pushToUser } from "./apns";

/** Push categories the app offers in Settings › Notifications. */
export const PUSH_CATEGORIES = [
  { id: "account", title: "Account and sync", detail: "MT5 connection problems and sync status.", defaultOn: true },
  { id: "billing", title: "Subscription", detail: "Renewal problems and plan changes.", defaultOn: true },
  { id: "community", title: "Community replies", detail: "Replies to your posts.", defaultOn: false },
  { id: "market", title: "Market events", detail: "High-impact economic releases.", defaultOn: false },
] as const;

export type PushCategory = (typeof PUSH_CATEGORIES)[number]["id"];

/** Writes an in-app notification and, when the person allowed it, sends the same text as a push. Never throws. */
export async function notifyUser(userId: string, n: { category: PushCategory; title: string; body: string; href?: string }) {
  try {
    await db.insert(schema.notification).values({ userId, category: n.category, title: n.title, body: n.body, href: n.href ?? null });
    await pushToUser(userId, { category: n.category, title: n.title, body: n.body, href: n.href });
  } catch { /* a notification must never break the action that caused it */ }
}
