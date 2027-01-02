import Foundation

/// Screens a link can open: universal links on treidify.com / app.treidify.com, treidify:// links and push hrefs.
public enum DeepLink: Equatable, Sendable {
    case dashboard
    case markets(symbol: String?)
    case news(id: String?)
    case calendar
    case macro
    case coach
    case chartAnalysis
    case community
    case accounts
    case performance
    case journal
    case notifications
    case settings
    case plan
    case resetPassword(token: String)
    case signIn

    static let hosts: Set<String> = ["treidify.com", "www.treidify.com", "app.treidify.com"]

    /// Parses an https universal link, a treidify:// URL, or a server-relative href such as "/app/news/abc".
    public static func parse(_ url: URL) -> DeepLink? {
        var path: String
        if url.scheme == "treidify" {
            path = "/" + [url.host, url.path.isEmpty ? nil : String(url.path.dropFirst())].compactMap { $0 }.joined(separator: "/")
        } else if url.scheme == "https" || url.scheme == "http" {
            guard let host = url.host?.lowercased(), hosts.contains(host) else { return nil }
            path = url.path
        } else if url.scheme == nil {
            path = url.path
        } else { return nil }
        if path.hasPrefix("/app") { path = String(path.dropFirst(4)) }
        let parts = path.split(separator: "/").map(String.init)
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        switch parts.first {
        case nil, "dashboard": return .dashboard
        case "markets", "intelligence", "ai-analysis": return parts.count > 1 ? .markets(symbol: parts[1].uppercased()) : .markets(symbol: nil)
        case "news": return .news(id: parts.count > 1 ? parts[1] : nil)
        case "calendar": return .calendar
        case "macro": return .macro
        case "coach": return .coach
        case "chart-analysis": return .chartAnalysis
        case "community": return .community
        case "accounts": return .accounts
        case "performance": return .performance
        case "journal": return .journal
        case "notifications": return .notifications
        case "settings": return parts.count > 1 && parts[1] == "plan" ? .plan : .settings
        case "pricing": return .plan
        case "reset-password":
            guard let t = query.first(where: { $0.name == "token" })?.value, !t.isEmpty else { return .signIn }
            return .resetPassword(token: t)
        case "login": return .signIn
        default: return nil
        }
    }

    public static func parse(href: String) -> DeepLink? {
        guard let url = URL(string: href) else { return nil }
        return parse(url)
    }
}
