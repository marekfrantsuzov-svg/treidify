# Treidify iOS app: setup guide

Everything in the app is built and tested without any of the accounts below. These steps switch on the parts that
need Apple, Google or server credentials. Do them in order. Nothing here goes into the repository: keys go into
Vercel environment variables or GitHub secrets only.

App facts: name **Treidify**, bundle ID **com.treidify.app**, version **1.0.0**, iPhone only, iOS 17 or later.
The app talks to `https://app.treidify.com` and uses the same accounts, data and subscriptions as the website.

> Before signing is finalised: confirm which Apple Developer team ships the app. The current membership is an
> Individual account; the app is to be published by the organization UP ROAS OÜ (confirmed by Marek on
> 2 January 2027; the website legal pages name the same company). App Review expects financial apps to be published by a legal entity (guidelines 3.2.1(viii)
> and 5.1.1(ix)), so publish from the organization account. A bundle ID can be moved between teams with an app
> transfer, but it is simpler to register com.treidify.app on the final team from the start.

## 1. Apple Developer (developer.apple.com › Certificates, Identifiers & Profiles)

1. **Identifiers › App IDs › +** → App, Bundle ID *Explicit* `com.treidify.app`, description "Treidify".
   Enable capabilities: **Sign in with Apple** (primary App ID), **Associated Domains**, **Push Notifications**.
   In-App Purchase is on by default.
2. **Identifiers › Services IDs › +** → `com.treidify.web` (website sign-in). Enable Sign in with Apple › Configure:
   primary App ID `com.treidify.app`; domains `treidify.com`, `app.treidify.com`;
   return URL `https://app.treidify.com/api/auth/callback/apple`.
3. **Keys › +** → name "Treidify Sign in with Apple", enable **Sign in with Apple** (primary App ID
   com.treidify.app). Download the `.p8` once. Note the Key ID.
4. **Keys › +** → name "Treidify APNs", enable **Apple Push Notifications service (APNs)**, environment
   *Sandbox & Production*. Download the `.p8`. Note the Key ID. (One key can also carry both services.)
5. **Sign in with Apple for Email Communication** (Services › Sign in with Apple for Email Communication › Configure):
   register the domain that sends Treidify mail and the sender `noreply@treidify.com`, and pass SPF. Without this,
   verification and reset mails to `@privaterelay.appleid.com` addresses are dropped by Apple's relay.
6. Your **Team ID** is shown under Membership details.

## 2. Vercel environment (Production and Preview)

| Variable | Value |
| --- | --- |
| `APPLE_TEAM_ID` | Team ID |
| `APPLE_KEY_ID` | Sign in with Apple key ID |
| `APPLE_PRIVATE_KEY` | full contents of the Sign in with Apple `.p8` (multi-line is fine) |
| `APPLE_CLIENT_ID` | `com.treidify.web` (Services ID) |
| `APPLE_APP_BUNDLE_ID` | `com.treidify.app` |
| `APPLE_CLIENT_SECRET` | leave empty: the server now generates it from the key, so it never expires |
| `APNS_KEY_ID` | APNs key ID |
| `APNS_PRIVATE_KEY` | contents of the APNs `.p8` |
| `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` | web OAuth client (step 4) |
| `GOOGLE_IOS_CLIENT_ID` | iOS OAuth client ID (step 4) |
| `APPLE_IAP_ALLOW_SANDBOX` | `1` until launch (TestFlight and App Review purchase in the sandbox), see section 5 |
| `APPLE_IAP_DISABLE_ANNUAL` | `1` only if annual plans are not ready in App Store Connect |
| `TREIDIFY_PUBLIC_SUBSCRIPTIONS` | `1` when anyone (not only approved members) may subscribe |

Product IDs default to `com.treidify.app.{essential,premium}.{monthly,annual}`; override with
`APPLE_IAP_ESSENTIAL_MONTHLY`, `APPLE_IAP_ESSENTIAL_ANNUAL`, `APPLE_IAP_PREMIUM_MONTHLY`, `APPLE_IAP_PREMIUM_ANNUAL`
only if App Store Connect uses different IDs.

After changing variables, redeploy. `https://app.treidify.com/api/health` then reports Apple and Google sign-in as on.
`https://app.treidify.com/.well-known/apple-app-site-association` lists `TEAMID.com.treidify.app` once `APPLE_TEAM_ID`
is set (universal links and password autofill depend on it).

## 3. Database migration (needs Marek's approval)

The app adds four tables (migration `web/drizzle/0009_ios_app.sql`: App Store subscriptions, App Store notification
log, push devices, community blocks). It only creates new tables, indexes and foreign keys to `user`; it changes
no existing table or row. `web/scripts/predeploy.ts` applies it on the production build, before `next build`; if
it fails, the build stops and the current deployment keeps serving.

**What changes on the website after the merge.** Sign-in, dashboards and Stripe checkout work as before. The
website also recognises App Store subscriptions as a plan source, and Stripe checkout refuses a second subscription
for someone who already pays through the App Store (so nobody pays twice). Reading the new table is wrapped so that
a missing table never breaks access checks.

**Before merging**
1. Back up the production database: in Neon, create a branch from the `production` branch named `pre-ios-0009` (done by Marek on 2 January 2027; Branches › New
   branch, "Current point in time"). This is an instant copy-on-write snapshot. Neon's point-in-time restore is a
   second safety net within your plan's history window.
2. Check that Web CI and iOS CI are green on the PR.

**Rollback plan**
- App problem only: nothing to do on the server; the website is unaffected while the app is not released.
- Website problem after the deploy: in Vercel, Deployments › the previous production deployment › Instant
  Rollback. The old code ignores the four new tables, so no database change is needed. Then revert the merge
  commit on `main` when ready.
- Database problem (unexpected): the new tables can be dropped without touching existing data:
  `DROP TABLE app_store_notification, app_store_subscription, push_device, user_block;` and
  `DELETE FROM drizzle.__drizzle_migrations WHERE created_at = 1798890022622;` (the 0009 entry). As a last resort, restore `production` from the `pre-ios-0009` branch (Neon: Branches › production › Restore, source pre-ios-0009).

## 4. Google Cloud (console.cloud.google.com › APIs & Services)

1. **OAuth consent screen**: External, app name Treidify, support email, logo, authorised domain `treidify.com`,
   privacy `https://www.treidify.com/legal/privacy`, terms `https://www.treidify.com/legal/terms`. Scopes: `openid`,
   `email`, `profile` only. Publish the app (Production) so any Google account can sign in.
2. **Credentials › Create credentials › OAuth client ID › Web application** (website): authorised redirect URI
   `https://app.treidify.com/api/auth/callback/google`. → `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`.
3. **Create credentials › OAuth client ID › iOS**: bundle ID `com.treidify.app`, Team ID. → `GOOGLE_IOS_CLIENT_ID`.
   The iOS client has no secret.
4. In the repository, put the iOS client ID into `ios/Config/Treidify.xcconfig` (`GOOGLE_IOS_CLIENT_ID`) and its
   reversed form (`com.googleusercontent.apps.…`) into `GOOGLE_REVERSED_CLIENT_ID`. These are public values. The
   Google button stays hidden in the app until they are set.

## 5. App Store Connect (appstoreconnect.apple.com)

1. **Apps › + › New App**: iOS, name "Treidify" (or "Treidify: Trading Intelligence" if the name is taken), primary
   language English (U.S.), bundle ID com.treidify.app, SKU `treidify-ios`, full access.
2. **App Information**: category *Finance*, secondary *Business* (optional); content rights: the app shows
   third-party market data and news under Treidify's provider licences (check each provider allows display in a
   mobile app: Twelve Data, Finnhub, MetaApi); age rating questionnaire (no mature content; unrestricted web access
   *No*; user-generated content *Yes*, moderated), which gives 12+ or higher depending on answers. Set the
   **Regulated financial services** questions truthfully: Treidify gives analysis and education, it does not hold
   funds, execute trades or give personalised advice.
3. **Monetization › Subscriptions**: subscription group "Treidify". Products (auto-renewable):
   - `com.treidify.app.essential.monthly`, 1 month, USD 24.00
   - `com.treidify.app.essential.annual`, 1 year, the price point just below USD 195.84 (about 195)
   - `com.treidify.app.premium.monthly`, 1 month, USD 49.00
   - `com.treidify.app.premium.annual`, 1 year, the price point just below USD 399.84 (about 399)
   Levels: Premium products rank above Essential (upgrade/downgrade work automatically). Add a display name,
   description and review screenshot (Plan screen) for each. Let Apple set the other storefronts from the USD price
   or set them yourself. Any change to these prices needs Marek's approval.
4. **App Information › App Store Server Notifications**: Production and Sandbox URL
   `https://app.treidify.com/api/webhooks/app-store`, **Version 2**.
5. **Users and Access › Integrations › App Store Connect API**: create a key with the *App Manager* role for the
   TestFlight workflow. Download the `.p8`. Add GitHub repository secrets `APPLE_TEAM_ID`, `ASC_KEY_ID`,
   `ASC_ISSUER_ID`, `ASC_KEY_P8` (see docs/TESTFLIGHT.md). Never commit the key.
6. **Agreements, Tax, and Banking**: the Paid Apps agreement must be active before subscriptions work, even in
   TestFlight.
7. **App Privacy**: answers are in docs/IOS_APP_STORE.md.

## 6. Build, sign and upload

- On a Mac with Xcode 26 or later (required for uploads since 28 April 2026): open `ios/Treidify.xcodeproj`, select
  the Treidify target › Signing & Capabilities › Team, then Product › Archive › Distribute App › App Store Connect.
- Without a Mac: GitHub › Actions › **TestFlight** › Run workflow (needs the secrets from 5.5). The build number is
  the workflow run number.
- `ios/project.yml` is the source of the Xcode project; after editing it run `xcodegen generate` in `ios/`.

## 7. Local development

- Point a Debug build at another server with the `TREIDIFY_API_BASE` environment variable in the scheme, or edit
  `ios/Config/Treidify.xcconfig`. The StoreKit configuration file `ios/Treidify/Resources/Treidify.storekit` lets
  purchases run in the Simulator without App Store Connect (those transactions are signed by Xcode, not Apple, so the
  server correctly refuses them; use a sandbox account on a device to test the full path).
- `cd ios/Packages/TreidifyCore && swift test` runs the API contract tests (also on Linux).
