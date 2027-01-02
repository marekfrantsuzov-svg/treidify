import { mobile, ok } from "@/server/mobile/http";
import { ALL_ACCOUNTS, accountOverview, combinable, listAccounts } from "@/server/account-data";
import { accountDTO, accountPanel, marketDTO, readPeriodId } from "@/server/mobile/dto";
import { loadIntel } from "@/server/market/load";
import { economicCalendar, latestHeadlines } from "@/server/news/service";
import { hasFeature } from "@/server/entitlements";

export const dynamic = "force-dynamic";
export const maxDuration = 30;

/**
 * The Trading Dashboard in one call: accounts, the selected account's health/balance/P&L panel, the market read
 * (Gold, DXY, Silver with zones), the next high-impact events and the latest headlines (Premium). Each part
 * reports its own availability, so one missing provider never blanks the screen.
 */
export const GET = mobile(async ({ userId, timezone }, req) => {
  const u = new URL(req.url);
  const period = readPeriodId(u.searchParams.get("period"));
  const now = new Date();
  const accounts = await listAccounts(userId);
  const [overview, intel, news, cal, newsAllowed] = await Promise.all([
    accountOverview(userId, u.searchParams.get("account") ?? undefined, accounts),
    loadIntel().catch(() => null),
    latestHeadlines(8).catch(() => null),
    economicCalendar(now, new Date(now.getTime() + 3 * 86_400_000)).catch(() => null),
    hasFeature(userId, "news.basic"),
  ]);
  return ok({
    generatedAt: now.toISOString(),
    accounts: accounts.map(accountDTO),
    canCombine: !!combinable(accounts), allAccountsId: ALL_ACCOUNTS,
    panel: overview ? accountPanel(overview, period, timezone, now) : null,
    market: intel ? marketDTO(intel) : { mode: "error", message: "Market data could not be loaded.", instruments: [] },
    events: cal?.ok ? cal.data.filter((e) => e.importance === "high").slice(0, 6) : [],
    eventsStatus: cal ? (cal.ok ? { ok: true, vendor: cal.vendor, fetchedAt: cal.fetchedAt } : { ok: false, message: cal.message }) : { ok: false, message: "Calendar unavailable." },
    news: newsAllowed && news?.ok ? news.data.slice(0, 5) : [],
    newsStatus: !newsAllowed ? { ok: false, message: "News intelligence is part of Premium.", upgrade: true } : news ? (news.ok ? { ok: true, vendor: news.vendor, fetchedAt: news.fetchedAt } : { ok: false, message: news.message }) : { ok: false, message: "News unavailable." },
  });
}, { rate: ["dashboard", 40, 60_000] });
