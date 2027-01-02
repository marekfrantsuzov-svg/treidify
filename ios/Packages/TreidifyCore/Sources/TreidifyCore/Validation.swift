import Foundation

/// Client-side checks that mirror the server (Better Auth: passwords 10–128 characters). The server always decides.
public enum Validation {
    public static func isEmail(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count <= 254, let at = t.firstIndex(of: "@"), at != t.startIndex else { return false }
        let domain = t[t.index(after: at)...]
        return domain.contains(".") && !domain.hasPrefix(".") && !domain.hasSuffix(".") && !t.contains(" ")
    }

    public static func passwordProblem(_ p: String) -> String? {
        if p.count < 10 { return "Use at least 10 characters." }
        if p.count > 128 { return "Use at most 128 characters." }
        return nil
    }

    /// MetaTrader login: digits only, 3–20 long (server: /^\d{3,20}$/).
    public static func isMTLogin(_ s: String) -> Bool { (3...20).contains(s.count) && s.allSatisfy(\.isASCIIDigitChar) }

    /// Broker server as MetaTrader shows it (server: /^[\w .\-()]+$/, 2–80).
    public static func isMTServer(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard (2...80).contains(t.count) else { return false }
        return t.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || " _.-()".unicodeScalars.contains($0) }
    }
}

private extension Character { var isASCIIDigitChar: Bool { ("0"..."9").contains(self) } }
