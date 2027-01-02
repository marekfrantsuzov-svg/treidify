import { mobile, ok, fail } from "@/server/mobile/http";
import { deskItemDTO, marketDTO } from "@/server/mobile/dto";
import { loadDesk, loadIntel } from "@/server/market/load";
import { marketOverview } from "@/server/market/overview";
import { marketPrefs } from "@/server/market/prefs";
import { isSymbol } from "@/lib/markets/registry";

export const dynamic = "force-dynamic";
export const maxDuration = 30;

/**
 * Market Overview and AI Market Analysis data: the core read (Gold, DXY, Silver with buy/sell zones), the watchlist
 * rows and, with ?symbols=, up to six instruments from the registry. mode says whether prices are live, sample
 * (provider not connected, always labelled) or failed.
 */
export const GET = mobile(async ({ userId }, req) => {
  const raw = new URL(req.url).searchParams.get("symbols");
  if (raw) {
    const symbols = [...new Set(raw.split(",").map((s) => s.trim().toUpperCase()))];
    if (symbols.length > 6 || !symbols.every(isSymbol)) return fail(400, "Unknown or too many symbols.", "bad_request");
    const d = await loadDesk(symbols);
    return ok({ mode: d.mode, asOf: d.asOf, vendor: d.vendor, message: d.message, items: d.items.map(deskItemDTO) });
  }
  const [intel, overview, prefs] = await Promise.all([loadIntel(), marketOverview(), marketPrefs(userId)]);
  return ok({ core: marketDTO(intel), overview, desk: prefs.desk, favorites: prefs.favorites });
}, { rate: ["market", 30, 60_000] });
