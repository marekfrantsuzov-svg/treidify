import { fromAction, mobile } from "@/server/mobile/http";
import { loadDemoAccount, removeDemoAccount } from "@/server/actions/accounts";

export const dynamic = "force-dynamic";

/** Adds (POST) or removes (DELETE) the labelled sample account, so every screen can be explored before connecting MT5. */
export const POST = mobile(async () => fromAction(await loadDemoAccount(), 201), { rate: ["demo", 5, 3600_000] });
export const DELETE = mobile(async () => fromAction(await removeDemoAccount()), { rate: ["demo", 5, 3600_000] });
