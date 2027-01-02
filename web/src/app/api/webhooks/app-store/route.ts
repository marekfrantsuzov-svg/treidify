import { NextResponse } from "next/server";
import { z } from "zod";
import { reportError } from "@/lib/monitoring";
import { handleNotification } from "@/server/appstore/service";

export const dynamic = "force-dynamic";

/**
 * App Store Server Notifications V2. Set this URL (https://app.treidify.com/api/webhooks/app-store) for both the
 * Production and Sandbox server URLs in App Store Connect › App Information. Apple signs every notification; the
 * signature chain is verified against Apple Root CA - G3 before anything changes. Answers 200 once applied (or for
 * a duplicate), so Apple stops retrying; 400 for anything that fails verification.
 */
export async function POST(req: Request) {
  const b = z.object({ signedPayload: z.string().min(20).max(200_000) }).safeParse(await req.json().catch(() => null));
  if (!b.success) return NextResponse.json({ error: "Bad request" }, { status: 400 });
  try {
    const r = await handleNotification(b.data.signedPayload);
    return NextResponse.json({ result: r.result }, { status: r.status });
  } catch (e) {
    reportError(e, { where: "webhook:app-store" });
    return NextResponse.json({ error: "Could not apply the notification." }, { status: 500 });
  }
}
