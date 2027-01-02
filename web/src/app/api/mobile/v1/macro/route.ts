import { fail, mobile, ok } from "@/server/mobile/http";
import { macroIndicators } from "@/server/macro/service";
import { deskItemDTO } from "@/server/mobile/dto";
import { loadDesk } from "@/server/market/load";
import { marketPrefs } from "@/server/market/prefs";
import { requireFeature } from "@/server/entitlements";

export const dynamic = "force-dynamic";
export const maxDuration = 30;

/** Macro Desk (Premium): official US rates, inflation, GDP and Treasury yields, plus the user's desk instruments. */
export const GET = mobile(async ({ userId }) => {
  const gate = await requireFeature(userId, "macro.advanced");
  if (!gate.ok) return fail(402, gate.error, "upgrade_required");
  const prefs = await marketPrefs(userId);
  const [macro, desk] = await Promise.all([macroIndicators(), loadDesk(["XAUUSD", ...prefs.desk])]);
  return ok({ macro, desk: { mode: desk.mode, asOf: desk.asOf, vendor: desk.vendor, message: desk.message, items: desk.items.map(deskItemDTO) } });
}, { rate: ["macro", 20, 60_000] });
