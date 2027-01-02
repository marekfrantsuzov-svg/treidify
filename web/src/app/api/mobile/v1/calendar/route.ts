import { fail, mobile, ok } from "@/server/mobile/http";
import { economicCalendar } from "@/server/news/service";

export const dynamic = "force-dynamic";

/** Economic calendar between ?from and ?to (ISO dates, at most 31 days; default today and the next 7 days). */
export const GET = mobile(async (_c, req) => {
  const u = new URL(req.url);
  const now = Date.now();
  const from = new Date(u.searchParams.get("from") ?? now - 86_400_000), to = new Date(u.searchParams.get("to") ?? now + 7 * 86_400_000);
  if (Number.isNaN(from.getTime()) || Number.isNaN(to.getTime()) || to <= from || to.getTime() - from.getTime() > 31 * 86_400_000) return fail(400, "Choose a range of up to 31 days.", "bad_request");
  const r = await economicCalendar(from, to);
  return r.ok ? ok({ vendor: r.vendor, fetchedAt: r.fetchedAt, items: r.data }) : fail(r.reason === "not-configured" ? 503 : 502, r.message, r.reason);
}, { rate: ["calendar", 30, 60_000] });
