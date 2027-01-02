import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Every failure the app can show, mapped from HTTP status and the server's { error, code } body.
public enum APIError: Error, Equatable, Sendable, LocalizedError {
    case signedOut
    /// Signed in, but membership is pending, expired or suspended (the state string from the server).
    case accessInactive(state: String?)
    case upgradeRequired(message: String)
    case aiConsentRequired
    case reauthRequired(message: String)
    case rateLimited
    case notConfigured(message: String)
    case notFound(message: String)
    case rejected(message: String, code: String?)
    case server(message: String)
    case offline
    case timeout
    case decoding(String)
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .signedOut: return "Please sign in again."
        case .accessInactive(let state):
            switch state {
            case "pending": return "Your account is waiting for approval. You can also start a subscription."
            case "expired": return "Your Treidify access has ended."
            case "suspended", "revoked": return "Your Treidify access is not active. Contact support@treidify.com."
            default: return "Your Treidify access is not active."
            }
        case .upgradeRequired(let m), .reauthRequired(let m), .notConfigured(let m), .notFound(let m), .server(let m): return m
        case .aiConsentRequired: return "Allow AI features first. You can change this any time in Settings."
        case .rateLimited: return "You’re going a little fast. Try again in a moment."
        case .rejected(let m, _): return m
        case .offline: return "You’re offline. Treidify will refresh when the connection is back."
        case .timeout: return "The server took too long to answer. Please try again."
        case .decoding: return "The app couldn’t read the server’s answer. Please update Treidify."
        case .transport(let m): return m
        }
    }

    /// Whether a retry button makes sense.
    public var isRetryable: Bool {
        switch self {
        case .offline, .timeout, .server, .rateLimited, .transport: return true
        default: return false
        }
    }

    private struct Body: Decodable { let error: String?; let code: String?; let state: String?; let message: String? }

    /// Maps a non-2xx response.
    public static func from(status: Int, data: Data) -> APIError {
        let b = try? JSONDecoder().decode(Body.self, from: data)
        let msg = b?.error ?? b?.message ?? "The request failed (\(status))."
        switch (status, b?.code) {
        case (401, "reauth_required"), (401, "reauth_failed"): return .reauthRequired(message: msg)
        case (401, _): return .signedOut
        case (403, "access_inactive"): return .accessInactive(state: b?.state)
        case (402, _), (_, "upgrade_required"): return .upgradeRequired(message: msg)
        case (412, _), (_, "ai_consent_required"): return .aiConsentRequired
        case (429, _): return .rateLimited
        case (503, _), (_, "not_configured"), (_, "not-configured"): return .notConfigured(message: msg)
        case (404, _): return .notFound(message: msg)
        case (500...599, _): return .server(message: msg)
        default: return .rejected(message: msg, code: b?.code)
        }
    }

    /// Maps URLSession errors.
    public static func from(urlError: URLError) -> APIError {
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff: return .offline
        case .timedOut: return .timeout
        default: return .transport(urlError.localizedDescription)
        }
    }
}
