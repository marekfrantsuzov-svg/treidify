import "server-only";
import { NextResponse } from "next/server";
import { eq } from "drizzle-orm";
import { rateLimit } from "@/lib/rate-limit";
import { reportError } from "@/lib/monitoring";
import { headers } from "next/headers";
import { auth } from "../auth";
import { memberAccess, type MemberAccess } from "../membership/access";
import { db, schema } from "../db";

/**
 * Shared plumbing for /api/mobile/v1. The iOS app authenticates with "Authorization: Bearer <session token>"
 * (Better Auth bearer plugin), so getSession() works exactly as it does for cookies. Every route answers JSON with
 * no caching; errors are { error, code } with a real HTTP status so the app can show the right state:
 *   401 signed_out · 403 access_inactive (with the access state) · 402 upgrade_required · 429 rate_limited · 503 not_configured
 */
/** Always validated against the database (no cookie cache), so a revoked or deleted session stops working at once. */
const getSession = async () => auth.api.getSession({ headers: await headers(), query: { disableCookieCache: true } });
export type MobileSession = NonNullable<Awaited<ReturnType<typeof getSession>>>;
export interface MobileCtx { session: MobileSession; userId: string; access: MemberAccess; timezone: string }

const H = { "Cache-Control": "private, no-store" };

export const ok = (data: unknown, status = 200) => NextResponse.json(data, { status, headers: H });
export const fail = (status: number, error: string, code: string, extra: Record<string, unknown> = {}) => NextResponse.json({ error, code, ...extra }, { status, headers: H });

interface Opts {
  /** false: any signed-in user (profile, plan, billing, deletion). Default true: active membership required. */
  member?: boolean;
  /** [bucket, max, windowMs] per user. */
  rate?: [string, number, number];
}

export function mobile(handler: (ctx: MobileCtx, req: Request, params: Record<string, string>) => Promise<Response>, opts: Opts = {}) {
  return async (req: Request, route?: { params?: Promise<Record<string, string>> }) => {
    try {
      const session = await getSession();
      if (!session) return fail(401, "Sign in to continue.", "signed_out");
      const access = await memberAccess(session.user.id);
      if (opts.member !== false && !access.allowed) {
        return fail(403, access.state === "pending" ? "Your account is waiting for approval, or you can start a subscription." : "Your Treidify access is not active.", "access_inactive", { state: access.state });
      }
      if (opts.rate && !rateLimit(`m:${opts.rate[0]}:${session.user.id}`, opts.rate[1], opts.rate[2]).ok) return fail(429, "Too many requests. Try again shortly.", "rate_limited");
      const [p] = await db.select({ tz: schema.profile.timezone }).from(schema.profile).where(eq(schema.profile.userId, session.user.id));
      const params = (await route?.params) ?? {};
      return await handler({ session, userId: session.user.id, access, timezone: p?.tz ?? "UTC" }, req, params);
    } catch (e) {
      // Server actions gate with redirect(); in an API that means "not allowed", never a page.
      const digest = (e as { digest?: string })?.digest ?? "";
      if (digest.startsWith("NEXT_REDIRECT")) return fail(403, "Not allowed.", "access_inactive");
      reportError(e, { where: `mobile:${new URL(req.url).pathname}` });
      return fail(500, "Something went wrong on our side. Please try again.", "server_error");
    }
  };
}

/** Parses a JSON body with a zod-like schema; returns the data or a 400 response. */
export async function body<T>(req: Request, schema: { safeParse: (v: unknown) => { success: true; data: T } | { success: false; error: { issues: { message: string }[] } } }): Promise<{ ok: true; data: T } | { ok: false; res: Response }> {
  let raw: unknown;
  try { raw = await req.json(); } catch { return { ok: false, res: fail(400, "Invalid JSON body.", "bad_request") }; }
  const r = schema.safeParse(raw);
  if (!r.success) return { ok: false, res: fail(400, r.error.issues[0]?.message ?? "Invalid request.", "bad_request") };
  return { ok: true, data: r.data };
}

/** Maps a server action's { ok, error } result to a response. */
export const fromAction = (r: { ok: boolean; error?: string; message?: string } & Record<string, unknown>, okStatus = 200) =>
  r.ok ? ok(r, okStatus) : fail(422, r.error ?? "Could not complete that.", (r as { upgrade?: boolean }).upgrade ? "upgrade_required" : "rejected");
