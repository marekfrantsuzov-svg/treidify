import Foundation

/// Build-time configuration from Info.plist (set per configuration in project.yml, never secrets).
enum AppConfig {
    private static func string(_ key: String) -> String? {
        let v = Bundle.main.object(forInfoDictionaryKey: key) as? String
        return v?.isEmpty == false && v?.hasPrefix("$(") == false ? v : nil
    }

    /// https://app.treidify.com in Release. Debug builds can point at a staging deployment (TREIDIFY_API_BASE).
    static var apiBase: URL {
        if let override = ProcessInfo.processInfo.environment["TREIDIFY_API_BASE"], let u = URL(string: override) { return u }
        return URL(string: string("TreidifyAPIBase") ?? "https://app.treidify.com")!
    }
    static let webBase = URL(string: "https://www.treidify.com")!

    /// Google iOS OAuth client id (public, not a secret). Empty hides the Google button.
    static var googleClientID: String? { string("TreidifyGoogleClientID") }
    /// The reversed client id, registered as a URL scheme for the OAuth redirect.
    static var googleRedirectScheme: String? {
        guard let id = googleClientID else { return nil }
        return id.split(separator: ".").reversed().joined(separator: ".")
    }

    static var appVersion: String { (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0" }
    static var build: String { (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1" }

    static let privacyURL = URL(string: "https://www.treidify.com/legal/privacy")!
    static let termsURL = URL(string: "https://www.treidify.com/legal/terms")!
    static let riskURL = URL(string: "https://www.treidify.com/legal/risk-disclosure")!
    static let subscriptionTermsURL = URL(string: "https://www.treidify.com/legal/subscription-terms")!
    static let supportURL = URL(string: "https://www.treidify.com/contact")!
    static let appleEULA = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let manageAppleSubscriptions = URL(string: "https://apps.apple.com/account/subscriptions")!

    /// UI tests and screenshots launch with these arguments.
    static var isUITest: Bool { ProcessInfo.processInfo.arguments.contains("-ui-testing") }
}
