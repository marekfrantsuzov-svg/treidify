# Getting Treidify onto an iPhone with TestFlight

Two GitHub Actions workflows run on GitHub's macOS machines, so no Mac or Xcode is needed locally.

- `.github/workflows/ios-ci.yml` runs on every push. It builds the app and runs the unit and UI tests in the iOS
  Simulator. It needs no Apple account.
- `.github/workflows/testflight.yml` is started by hand (Actions › TestFlight › Run workflow). It archives a signed
  build of `main` and uploads it to TestFlight. The build number is the workflow run number.

Internal TestFlight works on the current Individual membership; nothing here waits for the organization
conversion (the Team ID stays the same after it). In-app purchases in TestFlight need the Paid Apps agreement;
everything else works without it.

## One-time setup (owner)

1. **Bundle ID**: developer.apple.com › Certificates, Identifiers & Profiles › Identifiers › + › App IDs › App.
   Bundle ID `com.treidify.app` (Explicit); capabilities Sign in with Apple, Associated Domains, Push Notifications.
2. **App record**: appstoreconnect.apple.com › Apps › + › New App. iOS, name Treidify, English (U.S.),
   bundle ID `com.treidify.app`, SKU `treidify-ios`.
3. **API key**: App Store Connect › Users and Access › Integrations › App Store Connect API › Team Keys › +.
   Role **Admin** (xcodebuild needs it to create the signing certificate and profiles and to use cloud-managed
   distribution signing; App Manager keys fail with "Cloud signing permission error"). Note the Key ID and the
   Issuer ID, and download the `.p8` (it can only be downloaded once).
4. **GitHub secrets**: github.com/marekfrantsuzov-svg/treidify › Settings › Secrets and variables › Actions ›
   New repository secret: `APPLE_TEAM_ID` (Membership details on developer.apple.com), `ASC_KEY_ID`,
   `ASC_ISSUER_ID`, `ASC_KEY_P8` (the whole `.p8` file, including the BEGIN and END lines).
5. Run **Actions › TestFlight › Run workflow** on `main`. Processing in App Store Connect takes 10 to 30 minutes.
6. App Store Connect › TestFlight › Internal Testing: create a group, add yourself, and add the build. The export
   compliance question is already answered in the app (`ITSAppUsesNonExemptEncryption = NO`).
7. On the iPhone, install TestFlight from the App Store and accept the invite.

Secrets stay in GitHub's encrypted store. They are never committed and never shipped in the app. The workflow
deletes the key file from the runner when it finishes.

## What works before the server keys are set

Email sign-in, the dashboard, accounts (including the labelled sample account), markets, news, calendar, journal,
community and settings all use the live treidify.com backend. Sign in with Apple, Google sign-in and push
notifications switch on once their keys are in Vercel (docs/IOS_SETUP.md). Purchases need the subscription
products and the Paid Apps agreement.
