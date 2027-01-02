import XCTest

/// UI tests. The screenshot tour runs only when CI provides a local test server and a seeded account
/// (TREIDIFY_UI_BASE, TREIDIFY_UI_EMAIL, TREIDIFY_UI_PASSWORD); it signs in exactly as a person would.
final class TreidifyUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private var env: [String: String] { ProcessInfo.processInfo.environment }

    private func launch(reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"] + (reset ? ["-ui-reset"] : [])
        if let base = env["TREIDIFY_UI_BASE"] { app.launchEnvironment["TREIDIFY_API_BASE"] = base }
        app.launch()
        return app
    }

    func testSignInScreenOffersEmailAndHidesUnconfiguredProviders() {
        let app = launch()
        XCTAssertTrue(app.buttons["submit"].waitForExistence(timeout: 15))
        // The CI server has no Apple or Google keys, so /api/health reports both off and the buttons stay hidden.
        sleep(2)
        XCTAssertFalse(app.buttons["apple-sign-in"].exists || app.otherElements["apple-sign-in"].exists)
        XCTAssertFalse(app.buttons["google-sign-in"].exists)
        XCTAssertTrue(app.textFields["email"].exists)
        XCTAssertTrue(app.buttons["Forgot password?"].exists)
    }

    func testWrongPasswordShowsAnError() throws {
        guard env["TREIDIFY_UI_BASE"] != nil else { throw XCTSkip("needs the local test server") }
        let app = launch()
        let email = app.textFields["email"]
        XCTAssertTrue(email.waitForExistence(timeout: 15))
        email.tap(); email.typeText("nobody@example.com")
        let pw = app.secureTextFields["password"]
        pw.tap(); pw.typeText("not-the-password-123")
        app.buttons["submit"].tap()
        XCTAssertTrue(app.staticTexts["auth-error"].waitForExistence(timeout: 20) || app.otherElements["auth-error"].waitForExistence(timeout: 1))
    }

    /// Signs in with the seeded account and captures every main screen (saved as test attachments).
    func testScreenshotTour() throws {
        guard let email = env["TREIDIFY_UI_EMAIL"], let password = env["TREIDIFY_UI_PASSWORD"] else { throw XCTSkip("no seeded account") }
        let app = launch()
        shot(app, "01-sign-in")
        let field = app.textFields["email"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap(); field.typeText(email)
        let pw = app.secureTextFields["password"]
        pw.tap(); pw.typeText(password)
        app.buttons["submit"].tap()

        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 40), "signed in and the tab bar appeared")
        XCTAssertTrue(app.staticTexts["Equity"].waitForExistence(timeout: 30), "the dashboard loaded real account data")
        shot(app, "02-dashboard")
        app.swipeUp(); sleep(1)
        shot(app, "03-dashboard-health")

        tabs.buttons["Markets"].tap(); sleep(5)
        shot(app, "04-markets")
        let firstRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'XAUUSD'")).firstMatch
        if firstRow.waitForExistence(timeout: 5) { firstRow.tap(); sleep(6); shot(app, "05-instrument") ; app.navigationBars.buttons.firstMatch.tap() }

        tabs.buttons["News"].tap(); sleep(4)
        shot(app, "06-news")
        segment(app, "Calendar", title: "Economic Calendar"); sleep(4)
        shot(app, "07-calendar")
        segment(app, "Macro", title: "Macro Desk"); sleep(5)
        shot(app, "08-macro")

        tabs.buttons["AI Coach"].tap(); sleep(5)
        shot(app, "09-coach")

        tabs.buttons["More"].tap(); sleep(2)
        shot(app, "10-more")
        app.buttons["Community feed"].tap(); sleep(4)
        shot(app, "11-community")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Plan and billing"].tap(); sleep(4)
        shot(app, "12-plan")
        app.navigationBars.buttons.firstMatch.tap()
        let delete = app.buttons["Delete account"]
        for _ in 0..<4 where !delete.isHittable { app.swipeUp() }
        delete.tap(); sleep(2)
        shot(app, "13-delete-account")
    }

    /// Taps a segment and waits for the screen title it leads to; the first tap after a tab switch can be lost
    /// in the transition, so it taps again (by coordinate as a last resort) until the title shows.
    private func segment(_ app: XCUIApplication, _ name: String, title: String) {
        let s = app.segmentedControls.buttons[name]
        let heading = app.navigationBars[title]
        for attempt in 0..<4 {
            if heading.exists { return }
            if s.waitForExistence(timeout: 3) {
                if attempt < 2 { s.tap() } else { s.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
            } else { app.buttons[name].firstMatch.tap() }
            _ = heading.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(heading.exists, "the \(name) segment opened \(title)")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        // Explicit PNG so the CI step can convert it (Xcode stores plain screenshot attachments as HEIC).
        let a = XCTAttachment(uniformTypeIdentifier: "public.png", name: name, payload: app.screenshot().pngRepresentation, userInfo: nil)
        a.lifetime = .keepAlways
        add(a)
    }
}
