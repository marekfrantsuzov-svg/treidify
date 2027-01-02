import { fail, mobile, ok } from "@/server/mobile/http";
import { accountOverview } from "@/server/account-data";
import { performancePanel, readPeriodId } from "@/server/mobile/dto";
import { requireFeature } from "@/server/entitlements";

export const dynamic = "force-dynamic";

/** Profit and loss analytics for one account and period (Essential and Premium). */
export const GET = mobile(async ({ userId, timezone }, req) => {
  const gate = await requireFeature(userId, "account.analytics");
  if (!gate.ok) return fail(402, gate.error, "upgrade_required");
  const u = new URL(req.url);
  const o = await accountOverview(userId, u.searchParams.get("account") ?? undefined);
  if (!o) return ok({ panel: null });
  return ok({ panel: performancePanel(o, readPeriodId(u.searchParams.get("period")), timezone) });
}, { rate: ["performance", 40, 60_000] });
