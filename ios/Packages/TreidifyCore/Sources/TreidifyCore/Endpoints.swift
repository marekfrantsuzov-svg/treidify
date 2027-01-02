import Foundation

/// Every request the app makes, in one place. Paths are relative to the API base (https://app.treidify.com).
public struct Endpoint: Sendable, Equatable {
    public enum Method: String, Sendable { case get = "GET", post = "POST", patch = "PATCH", delete = "DELETE" }
    public let method: Method
    public let path: String
    public var query: [URLQueryItem] = []
    public var body: Data? = nil
    public var contentType: String = "application/json"
    public var timeout: TimeInterval = 30

    public init(_ method: Method, _ path: String, query: [URLQueryItem] = [], body: Data? = nil, contentType: String = "application/json", timeout: TimeInterval = 30) {
        self.method = method; self.path = path; self.query = query; self.body = body; self.contentType = contentType; self.timeout = timeout
    }

    public func url(base: URL) -> URL {
        var c = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query }
        return c.url!
    }

    static func json(_ method: Method, _ path: String, _ object: [String: Any?]) -> Endpoint {
        let clean = object.compactMapValues { $0 }
        return Endpoint(method, path, body: try? JSONSerialization.data(withJSONObject: clean, options: [.sortedKeys]))
    }
}

public enum API {
    // Better Auth
    public static func signIn(email: String, password: String) -> Endpoint { .json(.post, "/api/auth/sign-in/email", ["email": email, "password": password, "rememberMe": true]) }
    public static func signUp(name: String, email: String, password: String) -> Endpoint { .json(.post, "/api/auth/sign-up/email", ["name": name, "email": email, "password": password, "callbackURL": "/app"]) }
    public static func verifyTOTP(code: String) -> Endpoint { .json(.post, "/api/auth/two-factor/verify-totp", ["code": code, "trustDevice": true]) }
    public static func verifyBackupCode(_ code: String) -> Endpoint { .json(.post, "/api/auth/two-factor/verify-backup-code", ["code": code]) }
    public static func requestPasswordReset(email: String) -> Endpoint { .json(.post, "/api/auth/request-password-reset", ["email": email, "redirectTo": "https://app.treidify.com/reset-password"]) }
    public static func resetPassword(token: String, newPassword: String) -> Endpoint { .json(.post, "/api/auth/reset-password", ["token": token, "newPassword": newPassword]) }
    public static func sendVerificationEmail(email: String) -> Endpoint { .json(.post, "/api/auth/send-verification-email", ["email": email, "callbackURL": "/app"]) }
    public static func signOut() -> Endpoint { .json(.post, "/api/auth/sign-out", [:]) }
    /// Native Sign in with Apple / Google: the provider's ID token (and the raw nonce for Apple).
    public static func signInSocial(provider: String, idToken: String, nonce: String?, accessToken: String? = nil, firstName: String? = nil, lastName: String? = nil) -> Endpoint {
        var token: [String: Any] = ["token": idToken]
        if let nonce { token["nonce"] = nonce }
        if let accessToken { token["accessToken"] = accessToken }
        if firstName != nil || lastName != nil { token["user"] = ["name": ["firstName": firstName ?? "", "lastName": lastName ?? ""]] }
        return .json(.post, "/api/auth/sign-in/social", ["provider": provider, "idToken": token])
    }
    public static func linkSocial(provider: String, idToken: String, nonce: String?) -> Endpoint {
        var token: [String: Any] = ["token": idToken]
        if let nonce { token["nonce"] = nonce }
        return .json(.post, "/api/auth/link-social", ["provider": provider, "idToken": token, "callbackURL": "/app"])
    }
    public static func unlink(provider: String) -> Endpoint { .json(.post, "/api/auth/unlink-account", ["providerId": provider]) }
    public static func changePassword(current: String, new: String) -> Endpoint { .json(.post, "/api/auth/change-password", ["currentPassword": current, "newPassword": new, "revokeOtherSessions": true]) }

    // Mobile API v1
    private static let v1 = "/api/mobile/v1"
    public static let me = Endpoint(.get, "\(v1)/me")
    public static func updateProfile(_ fields: [String: Any?]) -> Endpoint { .json(.patch, "\(v1)/me", fields) }
    public static func dashboard(account: String?, period: String) -> Endpoint { Endpoint(.get, "\(v1)/dashboard", query: q(["account": account, "period": period])) }
    public static func performance(account: String?, period: String) -> Endpoint { Endpoint(.get, "\(v1)/performance", query: q(["account": account, "period": period])) }
    public static func journal(account: String?, page: Int) -> Endpoint { Endpoint(.get, "\(v1)/journal", query: q(["account": account, "page": String(page)])) }
    public static func saveJournal(tradeId: String, note: JournalNote) -> Endpoint { .json(.post, "\(v1)/journal", ["tradeId": tradeId, "notes": note.notes ?? "", "lessons": note.lessons ?? "", "setupTags": note.setupTags, "mistakeTags": note.mistakeTags]) }
    public static let accounts = Endpoint(.get, "\(v1)/accounts")
    public static func connectAccount(platform: String, server: String, login: String, password: String) -> Endpoint {
        .json(.post, "\(v1)/accounts", ["platform": platform, "server": server, "login": login, "password": password, "credential": "investor", "confirmReadOnly": true])
    }
    public static func account(_ id: String) -> Endpoint { Endpoint(.get, "\(v1)/accounts/\(id)") }
    public static func syncAccount(_ id: String) -> Endpoint { Endpoint(.post, "\(v1)/accounts/\(id)", timeout: 60) }
    public static func disconnectAccount(_ id: String) -> Endpoint { Endpoint(.delete, "\(v1)/accounts/\(id)", query: [URLQueryItem(name: "mode", value: "disconnect")]) }
    public static func deleteAccount(_ id: String) -> Endpoint { Endpoint(.delete, "\(v1)/accounts/\(id)") }
    public static let addDemoAccount = Endpoint(.post, "\(v1)/accounts/demo")
    public static let removeDemoAccount = Endpoint(.delete, "\(v1)/accounts/demo")
    public static let market = Endpoint(.get, "\(v1)/market")
    public static func desk(_ symbols: [String]) -> Endpoint { Endpoint(.get, "\(v1)/market", query: [URLQueryItem(name: "symbols", value: symbols.joined(separator: ","))]) }
    public static func candles(symbol: String, timeframe: String) -> Endpoint { Endpoint(.get, "\(v1)/market/candles", query: q(["symbol": symbol, "tf": timeframe])) }
    public static let macro = Endpoint(.get, "\(v1)/macro")
    public static let news = Endpoint(.get, "\(v1)/news")
    public static func newsItem(_ id: String) -> Endpoint { Endpoint(.get, "\(v1)/news/\(id)") }
    public static func explainNews(_ id: String) -> Endpoint { Endpoint(.post, "\(v1)/news/\(id)", timeout: 60) }
    public static func calendar(from: Date, to: Date) -> Endpoint {
        let f = ISO8601DateFormatter()
        return Endpoint(.get, "\(v1)/calendar", query: q(["from": f.string(from: from), "to": f.string(from: to)]))
    }
    public static func coach(account: String?) -> Endpoint { Endpoint(.get, "\(v1)/coach", query: q(["account": account])) }
    public static func generateReview(period: String, account: String?) -> Endpoint { .json(.post, "\(v1)/coach", ["period": period, "accountId": account]).with(timeout: 90) }
    public static let community = Endpoint(.get, "\(v1)/community")
    public static func post(text: String) -> Endpoint { .json(.post, "\(v1)/community", ["text": text]) }
    public static func like(post: String) -> Endpoint { .json(.post, "\(v1)/community/posts/\(post)", ["action": "like"]) }
    public static func comment(post: String, text: String) -> Endpoint { .json(.post, "\(v1)/community/posts/\(post)", ["action": "comment", "text": text]) }
    public static func deletePost(_ id: String) -> Endpoint { Endpoint(.delete, "\(v1)/community/posts/\(id)") }
    public static func report(type: String, id: String, reason: String, details: String?) -> Endpoint { .json(.post, "\(v1)/community/report", ["targetType": type, "targetId": id, "reason": reason, "details": details]) }
    public static let blocks = Endpoint(.get, "\(v1)/community/blocks")
    public static func block(user: String) -> Endpoint { .json(.post, "\(v1)/community/blocks", ["userId": user]) }
    public static func unblock(user: String) -> Endpoint { Endpoint(.delete, "\(v1)/community/blocks", query: [URLQueryItem(name: "userId", value: user)]) }
    public static let moderation = Endpoint(.get, "\(v1)/community/moderation")
    public static func moderate(report: String, action: String) -> Endpoint { .json(.post, "\(v1)/community/moderation", ["reportId": report, "action": action]) }
    public static let notifications = Endpoint(.get, "\(v1)/notifications")
    public static let markAllRead = Endpoint.json(.post, "\(v1)/notifications", ["markAllRead": true])
    public static func setPush(_ prefs: [(String, Bool)]) -> Endpoint { .json(.post, "\(v1)/notifications", ["prefs": prefs.map { ["id": $0.0, "push": $0.1] }]) }
    public static func registerDevice(token: String, sandbox: Bool, appVersion: String, timezone: String) -> Endpoint {
        .json(.post, "\(v1)/devices", ["token": token, "environment": sandbox ? "sandbox" : "production", "appVersion": appVersion, "locale": Locale.current.identifier, "timezone": timezone])
    }
    public static func unregisterDevice(token: String) -> Endpoint { Endpoint(.delete, "\(v1)/devices", query: [URLQueryItem(name: "token", value: token)]) }
    public static let billing = Endpoint(.get, "\(v1)/billing")
    public static func submitTransactions(_ items: [(signed: String, renewal: String?)]) -> Endpoint {
        .json(.post, "\(v1)/billing/apple", ["transactions": items.map { t -> [String: Any] in var d: [String: Any] = ["signedTransaction": t.signed]; if let r = t.renewal { d["signedRenewalInfo"] = r }; return d }])
    }
    public static func deleteMyAccount(password: String?, appleAuthorizationCode: String?) -> Endpoint {
        .json(.delete, "\(v1)/account", ["confirm": "DELETE", "password": password, "appleAuthorizationCode": appleAuthorizationCode]).with(timeout: 60)
    }

    static func q(_ d: [String: String?]) -> [URLQueryItem] { d.sorted { $0.key < $1.key }.compactMap { k, v in v.map { URLQueryItem(name: k, value: $0) } } }
}

extension Endpoint {
    func with(timeout: TimeInterval) -> Endpoint { var e = self; e.timeout = timeout; return e }
}
