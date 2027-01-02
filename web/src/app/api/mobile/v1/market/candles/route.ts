import { fail, mobile, ok } from "@/server/mobile/http";
import { getSeries, marketDataStatus } from "@/server/market/service";
import { isMarketSymbol, isTimeframe } from "@/server/market/instruments";

export const dynamic = "force-dynamic";

/** OHLC bars for the interactive chart. No sample bars here: when the provider is off the app says so. */
export const GET = mobile(async (_c, req) => {
  const u = new URL(req.url);
  const symbol = u.searchParams.get("symbol") ?? "", tf = u.searchParams.get("tf") ?? "";
  if (!isMarketSymbol(symbol) || !isTimeframe(tf)) return fail(400, "Unknown symbol or timeframe.", "bad_request");
  if (!marketDataStatus().configured) return fail(503, "Live market data is not connected.", "not_configured");
  const r = await getSeries(symbol, tf, 300);
  if (!r.ok) return fail(r.reason === "rate-limited" ? 429 : 502, r.message, r.reason);
  return ok(r);
}, { rate: ["candles", 60, 60_000] });
