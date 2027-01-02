import { z } from "zod";
import { body, fail, fromAction, mobile, ok } from "@/server/mobile/http";
import { and, eq, inArray } from "drizzle-orm";
import { accountOverview } from "@/server/account-data";
import { tradesPage } from "@/server/mobile/dto";
import { db, schema } from "@/server/db";
import { saveJournalEntry } from "@/server/actions/journal";

export const dynamic = "force-dynamic";

/** Closed trades, newest first, 25 per page, with the user's journal notes for them. */
export const GET = mobile(async ({ userId }, req) => {
  const u = new URL(req.url);
  const page = Math.max(0, Math.min(10_000, Number(u.searchParams.get("page") ?? 0) | 0));
  const o = await accountOverview(userId, u.searchParams.get("account") ?? undefined);
  if (!o) return ok({ page: null });
  const p = tradesPage(o, page);
  const ids = p.trades.map((t) => t.id);
  const notes = ids.length ? await db.select().from(schema.journalEntry).where(and(eq(schema.journalEntry.userId, userId), inArray(schema.journalEntry.closedTradeId, ids))) : [];
  const byTrade = new Map(notes.map((n) => [n.closedTradeId, n]));
  return ok({ page: { ...p, trades: p.trades.map((t) => { const n = byTrade.get(t.id); return { ...t, journal: n ? { notes: n.notes, lessons: n.lessons, setupTags: n.setupTags, mistakeTags: n.mistakeTags } : null }; }) } });
}, { rate: ["journal", 60, 60_000] });

const entry = z.object({ tradeId: z.string().uuid(), notes: z.string().max(4000).default(""), lessons: z.string().max(2000).default(""), setupTags: z.array(z.string().max(32)).max(10).default([]), mistakeTags: z.array(z.string().max(32)).max(10).default([]) });

export const POST = mobile(async (_c, req) => {
  const b = await body(req, entry);
  if (!b.ok) return b.res;
  return fromAction(await saveJournalEntry(b.data));
}, { rate: ["journal-save", 30, 60_000] });
