import XCTest
import SwiftUI
import TreidifyCore
@testable import Treidify

@MainActor
final class AppStateTests: XCTestCase {
    private func me(allowed: Bool, state: String, onboarded: Bool) throws -> Me {
        let json = """
        {"apiVersion":1,"user":{"id":"u1","name":"A","email":"a@example.com","emailVerified":true,"username":null,"image":null,"twoFactorEnabled":false,"createdAt":"2027-01-01T00:00:00.000Z"},
         "profile":{"timezone":"UTC","experience":null,"instruments":[],"country":null,"bio":null,"onboarded":\(onboarded),"riskAcknowledgedAt":null,"aiConsent":false},
         "access":{"allowed":\(allowed),"state":"\(state)","source":"membership","plan":"premium","endsAt":null,"owner":false,"staff":false},
         "plan":{"id":"premium","name":"Premium","source":"grant","trialEndsAt":null,"accessEndsAt":null,"features":["coach"],"accounts":2},
         "signInMethods":["credential"],
         "services":{"sync":true,"marketData":true,"news":true,"ai":true,"billing":false,"signIn":{"email":true,"google":false,"apple":true}}}
        """
        return try TreidifyJSON.decoder().decode(Me.self, from: Data(json.utf8))
    }

    func testPhaseFollowsAccessAndOnboarding() throws {
        XCTAssertEqual(AppState.phase(for: try me(allowed: false, state: "pending", onboarded: true)), .inactive("pending"))
        XCTAssertEqual(AppState.phase(for: try me(allowed: true, state: "active", onboarded: false)), .onboarding)
        XCTAssertEqual(AppState.phase(for: try me(allowed: true, state: "active", onboarded: true)), .ready)
    }

    func testDeepLinksRouteToTabsAndScreens() {
        let app = AppState()
        app.phase = .ready
        app.open(.markets(symbol: "XAUUSD"))
        XCTAssertEqual(app.tab, .markets)
        XCTAssertEqual(app.paths[.markets], [.instrument("XAUUSD")])
        app.open(.calendar)
        XCTAssertEqual(app.tab, .news)
        XCTAssertEqual(app.newsSegment, .calendar)
        app.open(.plan)
        XCTAssertEqual(app.tab, .more)
        XCTAssertEqual(app.paths[.more], [.plan])
        app.open(.news(id: "abc"))
        XCTAssertEqual(app.paths[.news], [.newsItem("abc")])
    }

    func testLinksOpenedBeforeSignInWaitAndResetTokensAreKept() {
        let app = AppState()
        app.phase = .signedOut
        app.open(.resetPassword(token: "t0k"))
        XCTAssertEqual(app.resetToken, "t0k")
        app.open(.coach)
        XCTAssertEqual(app.tab, .dashboard, "navigation waits until the person is signed in")
    }

    func testSelectingTheCurrentTabPopsToRoot() {
        let app = AppState()
        app.phase = .ready
        app.push(.performance, on: .dashboard)
        XCTAssertEqual(app.paths[.dashboard]?.count, 1)
        app.select(.dashboard)
        XCTAssertEqual(app.paths[.dashboard], [])
    }

    func testChartScreenshotsAreResizedUnderTheUploadLimit() {
        let size = CGSize(width: 4000, height: 3000)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in UIColor.systemPurple.setFill(); ctx.fill(CGRect(origin: .zero, size: size)) }
        let data = ChartAnalysisView.jpeg(img)
        XCTAssertNotNil(data)
        XCTAssertLessThan(data!.count, 10_000_000)
        XCTAssertEqual(UIImage(data: data!)?.size.width, 2400)
    }
}

final class LoadableTests: XCTestCase {
    @MainActor
    func testRefreshFailureKeepsTheLastGoodValue() async {
        var state: Loadable<Int> = .idle
        let binding = Binding(get: { state }, set: { state = $0 })
        await binding.run { 1 }
        XCTAssertEqual(state.value, 1)
        await binding.run { throw APIError.offline }
        XCTAssertEqual(state.value, 1)
        if case .loaded(_, let err) = state { XCTAssertEqual(err as? APIError, .offline) } else { XCTFail("expected loaded") }
    }

    @MainActor
    func testFirstFailureShowsTheError() async {
        var state: Loadable<Int> = .idle
        let binding = Binding(get: { state }, set: { state = $0 })
        await binding.run { throw APIError.server(message: "x") }
        if case .failed = state {} else { XCTFail("expected failed") }
    }
}
