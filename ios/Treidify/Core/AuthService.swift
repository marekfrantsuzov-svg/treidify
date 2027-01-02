import AuthenticationServices
import CryptoKit
import Foundation
import Security
import TreidifyCore
import UIKit

/// Sign-in flows against the existing Better Auth server: email + password (with two-step codes), Sign in with
/// Apple and Google with native ID tokens, password reset, and linking providers to the same Treidify account.
/// The same account works on treidify.com and in the app, so subscriptions and data carry over.
@MainActor
final class AuthService {
    enum Outcome { case signedIn, needsTwoFactor, verifyEmail(String) }

    private let api = APIClient.shared

    func signIn(email: String, password: String) async throws -> Outcome {
        api.resetAuthSession()
        let (d, http) = try await api.raw(API.signIn(email: email.trimmingCharacters(in: .whitespaces).lowercased(), password: password), session: api.auth, authenticated: false)
        let r = try TreidifyJSON.decoder().decode(SignInResponse.self, from: d)
        if r.twoFactorRedirect == true { return .needsTwoFactor }
        try store(http: http, body: r)
        return .signedIn
    }

    func verifyTwoFactor(code: String, backup: Bool) async throws {
        let e = backup ? API.verifyBackupCode(code) : API.verifyTOTP(code: code)
        let (d, http) = try await api.raw(e, session: api.auth, authenticated: false)
        try store(http: http, body: try? TreidifyJSON.decoder().decode(SignInResponse.self, from: d))
    }

    func signUp(name: String, email: String, password: String) async throws -> Outcome {
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        try await api.raw(API.signUp(name: name.trimmingCharacters(in: .whitespaces), email: mail, password: password), session: api.auth, authenticated: false)
        // Email verification is required before the first sign-in (same rule as the website).
        return .verifyEmail(mail)
    }

    func resendVerification(email: String) async throws { try await api.raw(API.sendVerificationEmail(email: email), authenticated: false) }
    func requestReset(email: String) async throws { try await api.raw(API.requestPasswordReset(email: email.trimmingCharacters(in: .whitespaces).lowercased()), authenticated: false) }
    func resetPassword(token: String, newPassword: String) async throws { try await api.raw(API.resetPassword(token: token, newPassword: newPassword), authenticated: false) }

    /// Native Sign in with Apple. The server verifies Apple's ID token (audience com.treidify.app) and the nonce.
    func signInWithApple(_ credential: ASAuthorizationAppleIDCredential, rawNonce: String) async throws {
        guard let tokenData = credential.identityToken, let idToken = String(data: tokenData, encoding: .utf8) else { throw APIError.rejected(message: "Apple did not return a sign-in token.", code: nil) }
        let e = API.signInSocial(provider: "apple", idToken: idToken, nonce: rawNonce, firstName: credential.fullName?.givenName, lastName: credential.fullName?.familyName)
        let (d, http) = try await api.raw(e, session: api.auth, authenticated: false)
        try store(http: http, body: try? TreidifyJSON.decoder().decode(SignInResponse.self, from: d))
    }

    func signInWithGoogle(anchor: ASPresentationAnchor) async throws {
        let g = try await GoogleSignIn().signIn(anchor: anchor)
        let (d, http) = try await api.raw(API.signInSocial(provider: "google", idToken: g.idToken, nonce: g.nonce, accessToken: g.accessToken), session: api.auth, authenticated: false)
        try store(http: http, body: try? TreidifyJSON.decoder().decode(SignInResponse.self, from: d))
    }

    func linkApple(_ credential: ASAuthorizationAppleIDCredential, rawNonce: String) async throws {
        guard let tokenData = credential.identityToken, let idToken = String(data: tokenData, encoding: .utf8) else { return }
        try await api.send(API.linkSocial(provider: "apple", idToken: idToken, nonce: rawNonce))
    }

    func linkGoogle(anchor: ASPresentationAnchor) async throws {
        let g = try await GoogleSignIn().signIn(anchor: anchor)
        try await api.send(API.linkSocial(provider: "google", idToken: g.idToken, nonce: g.nonce))
    }

    func signOut() async {
        _ = try? await api.raw(API.signOut())
        Keychain.delete(Keychain.sessionToken)
        api.resetAuthSession()
    }

    private func store(http: HTTPURLResponse, body: SignInResponse?) throws {
        guard let token = http.value(forHTTPHeaderField: "set-auth-token") ?? body?.token, !token.isEmpty else {
            throw APIError.rejected(message: "Sign-in did not complete. Please try again.", code: nil)
        }
        Keychain.set(token, for: Keychain.sessionToken)
    }

    // MARK: Nonces for Sign in with Apple

    static func randomNonce(length: Int = 32) -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var bytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        return String(bytes.map { chars[Int($0) % chars.count] })
    }

    static func sha256(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
}

/// Google Sign-In without an SDK: OAuth 2.0 authorization code + PKCE in ASWebAuthenticationSession with the iOS
/// client id (no client secret on the device), then the ID token goes to Treidify's server for verification.
@MainActor
final class GoogleSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    struct Result { let idToken: String; let accessToken: String?; let nonce: String }
    private var anchor: ASPresentationAnchor?
    private var session: ASWebAuthenticationSession?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { anchor ?? ASPresentationAnchor() }

    func signIn(anchor: ASPresentationAnchor) async throws -> Result {
        guard let clientID = AppConfig.googleClientID, let scheme = AppConfig.googleRedirectScheme else { throw APIError.notConfigured(message: "Google sign-in is not set up yet.") }
        self.anchor = anchor
        let verifier = AuthService.randomNonce(length: 64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        let nonce = AuthService.randomNonce()
        let state = AuthService.randomNonce()
        let redirect = "\(scheme):/oauth2redirect"
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [
            .init(name: "client_id", value: clientID), .init(name: "redirect_uri", value: redirect), .init(name: "response_type", value: "code"),
            .init(name: "scope", value: "openid email profile"), .init(name: "code_challenge", value: challenge), .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state), .init(name: "nonce", value: nonce), .init(name: "prompt", value: "select_account"),
        ]
        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let s = ASWebAuthenticationSession(url: c.url!, callbackURLScheme: scheme) { url, error in
                if let url { cont.resume(returning: url) }
                else if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin { cont.resume(throwing: CancellationError()) }
                else { cont.resume(throwing: error ?? APIError.transport("Google sign-in failed.")) }
            }
            s.presentationContextProvider = self
            s.prefersEphemeralWebBrowserSession = false
            self.session = s
            s.start()
        }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard items.first(where: { $0.name == "state" })?.value == state, let code = items.first(where: { $0.name == "code" })?.value else {
            throw APIError.rejected(message: "Google sign-in was cancelled or could not be verified.", code: nil)
        }
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [.init(name: "client_id", value: clientID), .init(name: "code", value: code), .init(name: "code_verifier", value: verifier),
                           .init(name: "grant_type", value: "authorization_code"), .init(name: "redirect_uri", value: redirect)]
        req.httpBody = form.percentEncodedQuery?.data(using: .utf8)
        let (d, r) = try await URLSession.shared.data(for: req)
        struct Token: Decodable { let id_token: String?; let access_token: String? }
        guard (r as? HTTPURLResponse)?.statusCode == 200, let t = try? JSONDecoder().decode(Token.self, from: d), let id = t.id_token else {
            throw APIError.rejected(message: "Google did not return a sign-in token.", code: nil)
        }
        return Result(idToken: id, accessToken: t.access_token, nonce: nonce)
    }
}

extension Data {
    var base64URL: String { base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
}

/// The key window, for presenting web sign-in sheets.
@MainActor func keyWindow() -> UIWindow {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first ?? UIWindow()
}
