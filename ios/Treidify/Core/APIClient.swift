import Foundation
import os
import TreidifyCore

/// Talks to app.treidify.com. Data requests use an ephemeral session with no cookies and the Keychain token as a
/// Bearer header; the sign-in flow uses its own session so Better Auth's two-step cookie works, and the token from
/// the set-auth-token header is then stored. A 401 signs the app out.
final class APIClient: @unchecked Sendable {
    static let shared = APIClient()
    private let log = Logger(subsystem: "com.treidify.app", category: "api")

    private let data: URLSession
    private(set) var auth: URLSession
    private let decoder = TreidifyJSON.decoder()
    var base: URL { AppConfig.apiBase }
    /// Called on the main actor when the server says the session is gone.
    var onSignedOut: (@MainActor () -> Void)?
    /// Called when the server says membership is no longer active (so the app re-reads /me and shows the gate).
    var onAccessChanged: (@MainActor () -> Void)?

    init() {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 30
        c.waitsForConnectivity = false
        c.httpAdditionalHeaders = ["User-Agent": "Treidify-iOS/\(AppConfig.appVersion) (\(AppConfig.build))", "Accept": "application/json"]
        data = URLSession(configuration: c)
        auth = APIClient.makeAuthSession()
    }

    private static func makeAuthSession() -> URLSession {
        let a = URLSessionConfiguration.ephemeral
        a.httpCookieStorage = HTTPCookieStorage()
        a.httpCookieAcceptPolicy = .always
        a.timeoutIntervalForRequest = 30
        return URLSession(configuration: a)
    }

    /// Fresh cookie jar for each sign-in attempt.
    func resetAuthSession() { auth = APIClient.makeAuthSession() }

    /// The session token. Kept in memory as well, so a Keychain that refuses writes (for example an unsigned
    /// Simulator build) never signs the person out mid-session; it is then simply not remembered after relaunch.
    private var memoryToken: String?
    var token: String? { memoryToken ?? Keychain.get(Keychain.sessionToken) }

    func setToken(_ t: String) {
        memoryToken = t
        Keychain.set(t, for: Keychain.sessionToken)
    }

    func clearToken() {
        memoryToken = nil
        Keychain.delete(Keychain.sessionToken)
    }

    func request(_ e: Endpoint, authenticated: Bool = true) -> URLRequest {
        var r = URLRequest(url: e.url(base: base), timeoutInterval: e.timeout)
        r.httpMethod = e.method.rawValue
        r.httpBody = e.body
        if e.body != nil { r.setValue(e.contentType, forHTTPHeaderField: "Content-Type") }
        // Better Auth checks the Origin of state-changing requests; the app is a trusted first-party client.
        r.setValue(base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")), forHTTPHeaderField: "Origin")
        if authenticated, let t = token { r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        return r
    }

    func send<T: Decodable>(_ e: Endpoint, as: T.Type = T.self) async throws -> T {
        let (d, _) = try await raw(e)
        do { return try decoder.decode(T.self, from: d) } catch { throw APIError.decoding(String(describing: error)) }
    }

    func send(_ e: Endpoint) async throws { _ = try await raw(e) }

    @discardableResult
    func raw(_ e: Endpoint, session: URLSession? = nil, authenticated: Bool = true) async throws -> (Data, HTTPURLResponse) {
        let req = request(e, authenticated: authenticated)
        let result: (Data, URLResponse)
        log.debug("→ \(e.method.rawValue, privacy: .public) \(e.path, privacy: .public)")
        do { result = try await load(req, session: session ?? data, idempotent: e.method == .get) }
        catch let u as URLError where u.code == .cancelled { log.debug("✕ cancelled \(e.path, privacy: .public)"); throw CancellationError() }
        catch let u as URLError { log.error("✕ \(e.path, privacy: .public) \(u.code.rawValue)"); throw APIError.from(urlError: u) }
        catch { log.error("✕ \(e.path, privacy: .public) \(String(describing: error), privacy: .public)"); throw error }
        log.debug("← \((result.1 as? HTTPURLResponse)?.statusCode ?? 0) \(e.path, privacy: .public)")
        guard let http = result.1 as? HTTPURLResponse else { throw APIError.transport("No response.") }
        guard (200..<300).contains(http.statusCode) else {
            let err = APIError.from(status: http.statusCode, data: result.0)
            if err == .signedOut, authenticated, token != nil, e.path.hasPrefix("/api/mobile") { await MainActor.run { onSignedOut?() } }
            if case .accessInactive = err { await MainActor.run { onAccessChanged?() } }
            throw err
        }
        return (result.0, http)
    }

    /// A read that stalls on a dead keep-alive connection or drops mid-flight is tried once more on a fresh
    /// connection, so a screen does not sit on its placeholder until the person pulls to refresh.
    private func load(_ req: URLRequest, session: URLSession, idempotent: Bool) async throws -> (Data, URLResponse) {
        do { return try await session.data(for: req) }
        catch let u as URLError where idempotent && [.timedOut, .networkConnectionLost].contains(u.code) {
            log.error("↻ \(req.url?.path ?? "", privacy: .public) \(u.code.rawValue)")
            var again = req
            again.timeoutInterval = min(req.timeoutInterval, 20)
            return try await session.data(for: again)
        }
    }

    /// Multipart upload (chart screenshots).
    func upload<T: Decodable>(_ path: String, fileField: String, fileName: String, mime: String, data file: Data, fields: [String: String], as: T.Type = T.self) async throws -> T {
        let boundary = "treidify-\(UUID().uuidString)"
        var body = Data()
        for (k, v) in fields { body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n".data(using: .utf8)!) }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(fileField)\"; filename=\"\(fileName)\"\r\nContent-Type: \(mime)\r\n\r\n".data(using: .utf8)!)
        body.append(file)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        let e = Endpoint(.post, path, body: body, contentType: "multipart/form-data; boundary=\(boundary)", timeout: 90)
        return try await send(e, as: T.self)
    }
}

extension APIError: APIErrorConvertible {
    var title: String {
        switch self {
        case .offline: return "You’re offline"
        case .upgradeRequired: return "Part of a higher plan"
        case .notConfigured: return "Not available yet"
        case .accessInactive: return "Access not active"
        case .aiConsentRequired: return "AI features are off"
        case .rateLimited: return "Slow down a little"
        default: return "Something went wrong"
        }
    }
    var icon: String {
        switch self {
        case .offline: return "wifi.slash"
        case .upgradeRequired: return "lock.fill"
        case .notConfigured: return "hourglass"
        case .aiConsentRequired: return "sparkles"
        default: return "exclamationmark.triangle"
        }
    }
    var retryable: Bool { isRetryable }
}

protocol APIErrorConvertible {
    var title: String { get }
    var icon: String { get }
    var retryable: Bool { get }
}
