import { NextResponse } from "next/server";
import { APP_BUNDLE_ID } from "@/server/appstore/products";

export const dynamic = "force-dynamic";

/**
 * Universal links and Password AutoFill for the iOS app. Served on treidify.com and app.treidify.com without a
 * redirect (Apple does not follow redirects here). Needs APPLE_TEAM_ID; until it is set the file lists no apps, so
 * links keep opening in Safari.
 */
export function GET() {
  const team = process.env.APPLE_TEAM_ID?.trim();
  const appIDs = team ? [`${team}.${APP_BUNDLE_ID()}`] : [];
  return NextResponse.json({
    applinks: {
      details: appIDs.length ? [{
        appIDs,
        components: [
          { "/": "/app/*", comment: "Dashboard and every platform screen" },
          { "/": "/reset-password*", comment: "Password reset links from email" },
          { "/": "/login*", comment: "Sign-in and email verification returns" },
          { "/": "/pricing", comment: "Plans" },
        ],
      }] : [],
    },
    webcredentials: { apps: appIDs },
  }, { headers: { "Content-Type": "application/json", "Cache-Control": "public, max-age=3600" } });
}
