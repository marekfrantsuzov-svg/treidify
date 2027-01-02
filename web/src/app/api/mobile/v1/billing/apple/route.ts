import { z } from "zod";
import { body, fail, mobile, ok } from "@/server/mobile/http";
import { applySignedTransaction } from "@/server/appstore/service";

export const dynamic = "force-dynamic";

const input = z.object({ transactions: z.array(z.object({ signedTransaction: z.string().min(20).max(64_000), signedRenewalInfo: z.string().max(64_000).nullish() })).min(1).max(20) });

/**
 * The app sends StoreKit 2 signed transactions (jwsRepresentation) after a purchase, on Restore Purchases and on
 * every transaction update. Each one is verified against Apple's root certificate before it changes access.
 */
export const POST = mobile(async ({ userId }, req) => {
  const b = await body(req, input);
  if (!b.ok) return b.res;
  const results = [];
  for (const t of b.data.transactions) results.push(await applySignedTransaction(userId, t.signedTransaction, t.signedRenewalInfo ?? null));
  const conflict = results.find((r) => !r.ok && r.code === "other_account");
  if (results.every((r) => !r.ok)) {
    const first = results[0]!;
    return fail(!first.ok ? first.status : 400, !first.ok ? first.error : "Could not apply the purchase.", !first.ok ? first.code : "rejected", { results });
  }
  return ok({ ok: true, results, warning: conflict && !conflict.ok ? conflict.error : null });
}, { member: false, rate: ["iap", 30, 600_000] });
