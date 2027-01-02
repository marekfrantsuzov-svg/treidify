import { eq } from "drizzle-orm";
import { fail, fromAction, mobile } from "@/server/mobile/http";
import { analyseChart } from "@/server/actions/chart-analysis";
import { db, schema } from "@/server/db";

export const dynamic = "force-dynamic";
export const maxDuration = 60;

/** AI chart screenshot analysis (multipart field "chart", optional "question"). The image is not stored. */
export const POST = mobile(async ({ userId }, req) => {
  const [p] = await db.select({ c: schema.profile.aiConsentAt }).from(schema.profile).where(eq(schema.profile.userId, userId));
  if (!p?.c) return fail(412, "Allow AI features in Settings first.", "ai_consent_required");
  let form: FormData;
  try { form = await req.formData(); } catch { return fail(400, "Send the screenshot as multipart form data.", "bad_request"); }
  return fromAction(await analyseChart(form));
}, { rate: ["chart-ai", 20, 3600_000] });
