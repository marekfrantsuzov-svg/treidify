import { z } from "zod";
import { body, fromAction, mobile, ok } from "@/server/mobile/http";
import { listAccounts } from "@/server/account-data";
import { accountDTO } from "@/server/mobile/dto";
import { connectTradingAccount } from "@/server/actions/accounts";
import { accountLimit } from "@/server/entitlements";
import { syncStatus } from "@/server/sync/service";

export const dynamic = "force-dynamic";
export const maxDuration = 60;

/** The user's MT4/MT5 accounts with sync state, plus the plan's account limit. */
export const GET = mobile(async ({ userId }) => {
  const [accounts, limit] = await Promise.all([listAccounts(userId), accountLimit(userId)]);
  return ok({ accounts: accounts.map(accountDTO), limit, syncAvailable: syncStatus().configured });
});

const connect = z.object({
  platform: z.enum(["mt4", "mt5"]), server: z.string().min(2).max(80), login: z.string().min(3).max(20),
  password: z.string().min(4).max(64), credential: z.enum(["investor", "master"]).default("investor"), confirmReadOnly: z.literal(true),
});

/**
 * Connects a MetaTrader account read-only through the existing MetaApi flow. The password travels over TLS to this
 * server and straight on to MetaApi; Treidify never stores or logs it, and the app never keeps it.
 */
export const POST = mobile(async (_c, req) => {
  const b = await body(req, connect);
  if (!b.ok) return b.res;
  return fromAction(await connectTradingAccount(b.data), 201);
}, { rate: ["connect", 6, 3600_000] });
