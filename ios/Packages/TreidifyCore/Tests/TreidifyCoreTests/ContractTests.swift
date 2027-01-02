import XCTest
@testable import TreidifyCore

/// Decodes JSON captured from the real Treidify server (web/src/app/api/mobile/v1, sample account, 2027-01-02).
/// If the server contract changes in a way the app can't read, these fail before a build reaches users.
final class ContractTests: XCTestCase {
    private func fixture<T: Decodable>(_ name: String, as: T.Type = T.self) throws -> T {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try TreidifyJSON.decoder().decode(T.self, from: Data(contentsOf: url))
    }

    func testSignIn() throws {
        let s: SignInResponse = try fixture("signin")
        XCTAssertNotNil(s.token)
        XCTAssertNil(s.twoFactorRedirect)
    }

    func testMe() throws {
        let me: Me = try fixture("me")
        XCTAssertEqual(me.apiVersion, 1)
        XCTAssertTrue(me.access.allowed)
        XCTAssertEqual(me.plan.id, "premium")
        XCTAssertTrue(me.plan.has("coach"))
        XCTAssertFalse(me.services.signIn.apple)
    }

    func testDashboard() throws {
        let d: Dashboard = try fixture("dashboard")
        let p = try XCTUnwrap(d.panel)
        XCTAssertTrue(p.account.sample)
        XCTAssertEqual(p.metrics.tradeCount, 140)
        XCTAssertEqual(p.health.components.count, 5)
        XCTAssertFalse(p.equityCurve.isEmpty)
        XCTAssertLessThanOrEqual(p.equityCurve.count, 120)
        XCTAssertEqual(d.market.instruments.map(\.symbol), ["XAUUSD", "DXY", "XAGUSD"])
        XCTAssertTrue(d.market.isSample)
        XCTAssertFalse(d.market.instruments[0].zones.isEmpty)
        XCTAssertFalse(d.newsStatus.ok)
    }

    func testPerformanceJournalAccounts() throws {
        let perf: PerformanceResponse = try fixture("performance")
        XCTAssertFalse(try XCTUnwrap(perf.panel).byMonth.isEmpty)
        let j: JournalResponse = try fixture("journal")
        XCTAssertEqual(j.page?.pageSize, 25)
        XCTAssertEqual(j.page?.trades.count, 25)
        let a: AccountsResponse = try fixture("accounts")
        XCTAssertEqual(a.accounts.count, 1)
    }

    func testMarketMacroDesk() throws {
        let m: MarketResponse = try fixture("market")
        XCTAssertFalse(m.overview.isEmpty)
        XCTAssertEqual(m.desk.count, 3)
        let macro: MacroResponse = try fixture("macro")
        XCTAssertEqual(macro.macro.rates.id, "rates")
        let desk: DeskResponse = try fixture("desk")
        XCTAssertEqual(desk.items.first?.category, "forex")
        let cal: CalendarResponse = try fixture("calendar")
        XCTAssertTrue(cal.items.isEmpty)
    }

    func testCoachCommunityNotificationsBilling() throws {
        let c: CoachResponse = try fixture("coach")
        XCTAssertEqual(c.periods.count, 3)
        XCTAssertFalse(c.observations.isEmpty)
        let f: FeedResponse = try fixture("community")
        XCTAssertFalse(f.posts.isEmpty)
        let n: NotificationsResponse = try fixture("notifications")
        XCTAssertEqual(n.prefs.count, 4)
        let b: BillingState = try fixture("billing")
        XCTAssertEqual(b.products.count, 4)
        XCTAssertNotNil(UUID(uuidString: b.appAccountToken))
        let blocks: BlocksResponse = try fixture("blocks")
        XCTAssertTrue(blocks.blocked.isEmpty)
    }
}

final class ErrorMappingTests: XCTestCase {
    private func body(_ s: String) -> Data { Data(s.utf8) }

    func testStatusAndCodes() {
        XCTAssertEqual(APIError.from(status: 401, data: body(#"{"error":"Sign in","code":"signed_out"}"#)), .signedOut)
        XCTAssertEqual(APIError.from(status: 401, data: body(#"{"error":"Enter your password","code":"reauth_required"}"#)), .reauthRequired(message: "Enter your password"))
        XCTAssertEqual(APIError.from(status: 403, data: body(#"{"error":"x","code":"access_inactive","state":"pending"}"#)), .accessInactive(state: "pending"))
        XCTAssertEqual(APIError.from(status: 402, data: body(#"{"error":"Premium","code":"upgrade_required"}"#)), .upgradeRequired(message: "Premium"))
        XCTAssertEqual(APIError.from(status: 412, data: body(#"{"error":"x","code":"ai_consent_required"}"#)), .aiConsentRequired)
        XCTAssertEqual(APIError.from(status: 429, data: Data()), .rateLimited)
        XCTAssertEqual(APIError.from(status: 503, data: body(#"{"error":"Not connected","code":"not_configured"}"#)), .notConfigured(message: "Not connected"))
        XCTAssertEqual(APIError.from(status: 500, data: body("<html>")), .server(message: "The request failed (500)."))
        XCTAssertEqual(APIError.from(status: 422, data: body(#"{"error":"Posts can’t include profit claims.","code":"rejected"}"#)), .rejected(message: "Posts can’t include profit claims.", code: "rejected"))
    }

    func testRetryable() {
        XCTAssertTrue(APIError.offline.isRetryable)
        XCTAssertFalse(APIError.signedOut.isRetryable)
        XCTAssertFalse(APIError.upgradeRequired(message: "").isRetryable)
    }
}

final class DeepLinkTests: XCTestCase {
    func testUniversalLinks() {
        XCTAssertEqual(DeepLink.parse(URL(string: "https://app.treidify.com/app")!), .dashboard)
        XCTAssertEqual(DeepLink.parse(URL(string: "https://app.treidify.com/app/news/abc123")!), .news(id: "abc123"))
        XCTAssertEqual(DeepLink.parse(URL(string: "https://www.treidify.com/app/markets/xauusd")!), .markets(symbol: "XAUUSD"))
        XCTAssertEqual(DeepLink.parse(URL(string: "https://app.treidify.com/app/settings/plan")!), .plan)
        XCTAssertEqual(DeepLink.parse(URL(string: "https://app.treidify.com/reset-password?token=t0k")!), .resetPassword(token: "t0k"))
        XCTAssertEqual(DeepLink.parse(URL(string: "https://app.treidify.com/reset-password")!), .signIn)
        XCTAssertNil(DeepLink.parse(URL(string: "https://evil.example.com/app/news")!))
        XCTAssertNil(DeepLink.parse(URL(string: "https://app.treidify.com/legal/terms")!))
    }

    func testCustomSchemeAndHrefs() {
        XCTAssertEqual(DeepLink.parse(URL(string: "treidify://coach")!), .coach)
        XCTAssertEqual(DeepLink.parse(URL(string: "treidify://markets/DXY")!), .markets(symbol: "DXY"))
        XCTAssertEqual(DeepLink.parse(href: "/app/community"), .community)
        XCTAssertEqual(DeepLink.parse(href: "/app/settings/plan"), .plan)
    }
}

final class FormattingAndValidationTests: XCTestCase {
    func testMoney() {
        XCTAssertEqual(Fmt.money(1234.5), "$1,234.50")
        XCTAssertEqual(Fmt.money(-20), "−$20.00")
        XCTAssertEqual(Fmt.money(20, signed: true), "+$20.00")
        XCTAssertEqual(Fmt.money(nil), "—")
        XCTAssertEqual(Fmt.money(.nan), "—")
    }

    func testPercentAndChange() {
        XCTAssertEqual(Fmt.percent(fraction: 0.6214), "62%")
        XCTAssertEqual(Fmt.percent(fraction: nil), "—")
        XCTAssertEqual(Fmt.change(percent: -0.1087), "−0.11%")
        XCTAssertEqual(Fmt.change(percent: 1.5), "+1.50%")
        XCTAssertEqual(Fmt.price(4104.3605, digits: 2), "4,104.36")
    }

    func testRelative() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(Fmt.relative(now.addingTimeInterval(-30), now: now), "just now")
        XCTAssertEqual(Fmt.relative(now.addingTimeInterval(-600), now: now), "10 min ago")
        XCTAssertEqual(Fmt.relative(now.addingTimeInterval(-7200), now: now), "2 h ago")
        XCTAssertEqual(Fmt.relative(now.addingTimeInterval(1800), now: now), "in 30 min")
    }

    func testValidation() {
        XCTAssertTrue(Validation.isEmail("marek@example.com"))
        XCTAssertFalse(Validation.isEmail("marek@"))
        XCTAssertFalse(Validation.isEmail("no spaces@x.com"))
        XCTAssertEqual(Validation.passwordProblem("short"), "Use at least 10 characters.")
        XCTAssertNil(Validation.passwordProblem("a-long-passphrase"))
        XCTAssertTrue(Validation.isMTLogin("51234567"))
        XCTAssertFalse(Validation.isMTLogin("12a"))
        XCTAssertTrue(Validation.isMTServer("ICMarketsSC-Live07"))
        XCTAssertFalse(Validation.isMTServer("bad/server"))
    }

    func testDates() {
        XCTAssertNotNil(TreidifyJSON.parseDate("2027-01-02T11:58:49.909Z"))
        XCTAssertNotNil(TreidifyJSON.parseDate("2027-01-02T11:58:49Z"))
        XCTAssertNotNil(TreidifyJSON.parseDate("2027-01-02"))
        XCTAssertNil(TreidifyJSON.parseDate("yesterday"))
    }
}

final class EndpointTests: XCTestCase {
    let base = URL(string: "https://app.treidify.com")!

    func testURLs() {
        XCTAssertEqual(API.dashboard(account: nil, period: "30D").url(base: base).absoluteString, "https://app.treidify.com/api/mobile/v1/dashboard?period=30D")
        XCTAssertEqual(API.candles(symbol: "XAUUSD", timeframe: "1H").url(base: base).absoluteString, "https://app.treidify.com/api/mobile/v1/market/candles?symbol=XAUUSD&tf=1H")
        XCTAssertEqual(API.disconnectAccount("a").method, .delete)
    }

    func testSocialBodyCarriesNonceAndName() throws {
        let e = API.signInSocial(provider: "apple", idToken: "jwt", nonce: "raw", firstName: "Ada", lastName: "L")
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(e.body)) as? [String: Any])
        XCTAssertEqual(obj["provider"] as? String, "apple")
        let token = try XCTUnwrap(obj["idToken"] as? [String: Any])
        XCTAssertEqual(token["nonce"] as? String, "raw")
        XCTAssertNotNil(token["user"])
    }

    func testDeleteAccountOmitsMissingFields() throws {
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(API.deleteMyAccount(password: nil, appleAuthorizationCode: "c").body)) as? [String: Any])
        XCTAssertEqual(obj["confirm"] as? String, "DELETE")
        XCTAssertNil(obj["password"])
        XCTAssertEqual(obj["appleAuthorizationCode"] as? String, "c")
    }

    func testPurchaseBody() throws {
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(API.submitTransactions([("jws", nil)]).body)) as? [String: Any])
        let list = try XCTUnwrap(obj["transactions"] as? [[String: Any]])
        XCTAssertEqual(list.first?["signedTransaction"] as? String, "jws")
        XCTAssertNil(list.first?["signedRenewalInfo"])
    }
}
