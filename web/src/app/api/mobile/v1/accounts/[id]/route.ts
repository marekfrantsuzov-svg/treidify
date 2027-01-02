import { z } from "zod";
import { fail, fromAction, mobile, ok } from "@/server/mobile/http";
import { connectionProgress, deleteTradingAccount, disconnectTradingAccount, syncTradingAccount } from "@/server/actions/accounts";
import { liveRefresh } from "@/server/sync/service";

export const dynamic = "force-dynamic";
export const maxDuration = 60;
const Id = z.string().uuid();

/** Live balance, equity and positions (shared hourly refresh) plus the connection progress for this account. */
export const GET = mobile(async ({ userId }, _req, { id }) => {
  if (!Id.safeParse(id).success) return fail(400, "Unknown account.", "bad_request");
  const [live, progress] = await Promise.all([liveRefresh(userId, id!, new Date(), true, false), connectionProgress(id!)]);
  if (!live) return fail(404, "Account not found.", "not_found");
  return ok({ live, progress });
}, { rate: ["account", 30, 60_000] });

/** Sync now. */
export const POST = mobile(async (_c, _req, { id }) => {
  if (!Id.safeParse(id).success) return fail(400, "Unknown account.", "bad_request");
  return fromAction(await syncTradingAccount(id!));
}, { rate: ["account-sync", 6, 600_000] });

/** ?mode=disconnect stops syncing and revokes access at MetaApi; default deletes the account and its synced data. */
export const DELETE = mobile(async (_c, req, { id }) => {
  if (!Id.safeParse(id).success) return fail(400, "Unknown account.", "bad_request");
  const mode = new URL(req.url).searchParams.get("mode");
  return fromAction(mode === "disconnect" ? await disconnectTradingAccount(id!) : await deleteTradingAccount(id!));
}, { rate: ["account-delete", 10, 600_000] });
