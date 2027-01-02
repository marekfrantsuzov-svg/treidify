# Treidify iOS: App Store pack

Metadata, privacy answers, review notes, TestFlight steps and the submission checklist for version 1.0.0.
Everything here describes what the app actually does; keep it that way when editing.

## Listing (English, U.S.)

**Name** (30): Treidify
**Subtitle** (30): Your Trading Intelligence
**Promotional text** (170): Connect MetaTrader read-only and see your Account Health, real P&L analytics and an AI coach that reviews your actual trades. Markets, news and macro in one place.
**Keywords** (100): trading journal,mt5,mt4,metatrader,forex,gold,analytics,trade coach,economic calendar,market news
**Category**: Finance
**Support URL**: https://www.treidify.com/contact
**Marketing URL**: https://www.treidify.com
**Privacy Policy URL**: https://www.treidify.com/legal/privacy
**Copyright**: 2027 UProas OÜ

**Description**

Treidify turns your MetaTrader history into clear, honest trading intelligence.

ACCOUNT HEALTH AND ANALYTICS
• Connect MT4 or MT5 with an investor (read-only) password. Treidify can read, never trade.
• Account Health score with its full methodology, balance, equity and floating P&L.
• Net P&L, win rate, profit factor, expectancy, drawdown and streaks for any period.
• Interactive equity and drawdown charts, results by month, symbol, session, weekday and side.
• Trade journal with notes, lessons and tags.

MARKET INTELLIGENCE
• AI Market Analysis for gold, the dollar index and more: multi-timeframe trend, buy and sell zones with the exact confirmation and invalidation rules.
• Live candlestick charts with zones drawn on the chart.
• Market Overview and watchlist.
• Real-time news with impact levels and an AI explanation of what a headline means.
• Economic Calendar and Macro Desk with official US rates, inflation, GDP and Treasury yields.

AI COACH
• Observations computed from your own trades, always on.
• Written daily, weekly and monthly reviews with concrete next steps (Premium).
• Chart screenshot analysis: structure, levels and scenarios from any chart image (Premium).
AI features are optional and only run after you allow them.

COMMUNITY
• Share ideas with other traders in a moderated feed. Report and block tools on every post.

YOUR ACCOUNT, EVERYWHERE
• One account for the app and treidify.com. Sign in with Apple, Google or email.
• Face ID lock, push notifications you choose, delete your account in the app at any time.

SUBSCRIPTIONS
Essential and Premium are available monthly or yearly as auto-renewing subscriptions. Payment is charged to your Apple Account. Subscriptions renew unless cancelled at least 24 hours before the end of the period; manage them in your Apple Account settings. A plan bought on treidify.com also works in the app.
Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/ · Subscription terms: https://www.treidify.com/legal/subscription-terms

Treidify provides analytics, market information and education. It does not execute trades, hold funds or give personalised investment advice. Trading leveraged products carries a high risk of loss.

## App Privacy (App Store Connect › App Privacy)

Tracking: **No**. No third-party advertising or analytics SDKs are in the app.

| Data type | Collected | Linked to user | Purpose |
| --- | --- | --- | --- |
| Contact Info › Name | Yes | Yes | App Functionality |
| Contact Info › Email Address | Yes | Yes | App Functionality |
| Financial Info › Other Financial Info (synced trading history, balances) | Yes | Yes | App Functionality |
| Purchases › Purchase History (subscription status) | Yes | Yes | App Functionality |
| User Content › Other User Content (journal notes, community posts and comments) | Yes | Yes | App Functionality |
| User Content › Photos or Videos | No (chart screenshots are analysed and not stored) | | |
| Identifiers › User ID | Yes | Yes | App Functionality |
| Identifiers › Device ID (push token) | Yes | Yes | App Functionality |
| Diagnostics, Location, Contacts, Browsing, Search, Usage Data | No | | |

These match `ios/Treidify/Resources/PrivacyInfo.xcprivacy`.

## Permissions the app asks for

- **Notifications**: only when the person taps "Turn on push notifications" in Settings › Notifications. Never at launch.
- **Face ID**: only when the person turns on the app lock (usage string in Info.plist).
- **Photos**: none. Chart screenshots are chosen with the system photo picker, which needs no permission.
- No location, contacts, camera, microphone, tracking or local-network prompts.

## App Review notes (paste into App Review Information › Notes)

> Treidify is an analytics and education app for retail traders. It connects to MetaTrader 4/5 accounts with an
> investor (read-only) password through our provider MetaApi, so it can read history but can never place or close
> trades. It does not hold funds, execute orders or give personalised investment advice.
>
> Demo account: [reviewer email] / [password]. The account is approved and has Premium access, and a connected
> sample trading account (clearly labelled "Sample") so every screen has content without a real broker account.
>
> Sign in: email and password, Sign in with Apple, or Google (all reach the same Treidify account, also used on
> treidify.com). Account deletion: More › Delete account (deletes immediately; Apple and Google users confirm by
> signing in again). Please test deletion with a newly created account so this review login keeps working.
>
> Subscriptions: More › Plan and billing shows the four auto-renewable subscriptions (StoreKit). A plan bought on
> treidify.com is also honoured in the app (guideline 3.1.3(b)); the app does not link to or mention web purchasing.
>
> AI: AI Coach reviews, news explanations and chart analysis are generated by Anthropic's Claude. Nothing is sent
> until the user turns on "Allow AI features" (onboarding or Settings › Privacy), which explains what is sent.
>
> Community (UGC): posts are filtered automatically (slurs, sexual content, threats, scams, contact details), every
> post and comment can be reported, users can be blocked (hides content both ways), content with three reports is
> hidden automatically, and reports are reviewed by our team within 24 hours. Contact: support@treidify.com.
> Posts marked "AI analyst" are written by Treidify's AI and labelled as such.
>
> Market data and news are licensed from our providers (Twelve Data, Finnhub). When a feed is unavailable the app
> says so; it never shows example prices as live.

## Reviewer account (App Review Information › Sign-in required)

Uses only features that already exist on production, and no real customer data:

1. On app.treidify.com, sign up with a mailbox Marek controls (for example `appreview@treidify.com`), name
   "App Review", and verify the email. Keep the password in the team password manager, never in the repository.
2. As the owner, open **Settings › Members**, find the account, choose **Approve and grant**, plan **Premium**,
   duration **90 days** (extend before it lapses while the app is in review).
3. Sign in to the app with it and tap **Explore with a sample account** on the dashboard. This adds the labelled
   "Sample MT5 account" (login SAMPLE, broker "Sample broker", 140 example trades). Its rows are stored with
   source `sample`, are always badged "Sample" and never count toward community verification. No broker
   connection, no real money, no other customer's data.
4. Optionally post one community idea from the account so the feed has the reviewer's own content.
5. Put the email and password into App Store Connect › App Review Information only. In the notes, ask the reviewer
   to test account deletion with a new account, so the review login keeps working.

The complimentary grant does not hide purchases: an approved account can still buy a subscription in the sandbox
(`canPurchase` in `/api/mobile/v1/billing`), so the reviewer can test StoreKit on the same login.

## Subscription products (App Store Connect › Monetization › Subscriptions)

Group **Treidify** (group display name "Treidify"). Premium is level 1 (highest), Essential level 2.

| Product ID | Reference name | Duration | Price (USD) | Display name | Description (45 characters max) |
| --- | --- | --- | --- | --- | --- |
| `com.treidify.app.premium.monthly` | Premium Monthly | 1 month | 49.00 | Premium | Full AI coach, analysis, news and macro |
| `com.treidify.app.premium.annual` | Premium Annual | 1 year | the price point just below 399.84 | Premium (yearly) | Full AI coach, analysis, news and macro |
| `com.treidify.app.essential.monthly` | Essential Monthly | 1 month | 24.00 | Essential | Account analytics, health score, journal |
| `com.treidify.app.essential.annual` | Essential Annual | 1 year | the price point just below 195.84 | Essential (yearly) | Account analytics, health score, journal |

Prices are Marek's decision of 2 January 2027; any change needs his approval. The website offers a 3-day trial;
an App Store introductory offer is not configured and would also need his approval. Each product needs a review
screenshot of the Plan screen. The website's own payment integration is separate and is not changed by the app.

## Screenshots

Required: 6.9-inch iPhone (1320 × 2868 or 1290 × 2796). Apple scales these for smaller iPhones.
The iOS CI run captures every main screen from the working app signed in against a local Treidify server
(artifact "ios-test-results", folder screenshots). For the store, retake them against production with the reviewer
account once live market data, news and AI are switched on there, so no screen shows a "not connected" state.
Suggested order: Dashboard, Account Health, Markets instrument with zones, News with AI impact, Calendar, AI Coach,
Analytics, Community.

## TestFlight

1. Finish docs/IOS_SETUP.md sections 1, 2, 4 and 5 (the Paid Apps agreement must be active for sandbox purchases).
2. Run GitHub › Actions › TestFlight (or archive in Xcode 26+). Processing takes 10 to 30 minutes.
3. App Store Connect › TestFlight: answer export compliance (the app only uses standard HTTPS: exempt; the Info.plist
   already says `ITSAppUsesNonExemptEncryption = NO`).
4. Internal testing: add team members; they install with the TestFlight app. External testing needs a short Beta App
   Review; reuse the review notes above.
5. Test on a device: sign in with each method, Face ID lock, push (Settings › Notifications › Turn on, then like a
   post from another account), a sandbox purchase and restore, a universal link (open
   `https://app.treidify.com/app/markets/XAUUSD` from Notes), account deletion with a throwaway account.

## Submission checklist

Accounts and legal
- [ ] Publish from the UProas OÜ organization account (conversion from Individual requested, awaiting Apple); the seller name must match the D-U-N-S record for registry code 14936308.
- [x] Privacy Policy, Terms and Subscription Terms name UProas OÜ and cover Apple payments and push notifications.
- [x] Privacy Policy and Terms give UProas OÜ's registry code 14936308 and address Katusepapi tn 4/1, 11412 Tallinn, Estonia.
- [ ] Provider licences allow display in a mobile app (Twelve Data, Finnhub, MetaApi terms).
- [ ] Paid Apps agreement, tax and banking active.

Server (each needs Marek's approval for production)
- [ ] Merge to main so migration 0009 runs.
- [ ] Vercel variables from docs/IOS_SETUP.md section 2; `/api/health` shows Apple and Google on.
- [ ] App Store Server Notifications V2 URL set; a sandbox purchase appears in More › Plan and billing.
- [ ] Reviewer account created on production.
- [ ] Set `APPLE_IAP_ALLOW_SANDBOX` as needed: App Review purchases in the sandbox against production, so keep it
      allowed (the server records the environment on every subscription).

App Store Connect
- [ ] App record, subscriptions (4 products, prices per Marek's decision), review screenshot per product.
- [ ] Listing text, keywords, screenshots, privacy answers, age rating, App Review notes with the demo account.
- [ ] Build uploaded with Xcode 26+, version 1.0.0, selected on the version page.

App
- [x] No WebView wrapper; native SwiftUI on the existing API.
- [x] Sign in with Apple offered next to Google (4.8); in-app account deletion (5.1.1(v)).
- [x] StoreKit for digital subscriptions, restore purchases, auto-renew disclosure, EULA and privacy links (3.1.1, 3.1.2).
- [x] No links or calls to action for web purchases inside the app.
- [x] Explicit consent before any data goes to the AI provider (5.1.2(i)).
- [x] UGC filter, report, block, contact, AI posts labelled (1.2).
- [x] Only notification and Face ID prompts, each on the person's action.
- [x] Privacy manifest with collected data and required-reason API use.
