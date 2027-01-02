import Foundation

/// Number and date formatting that matches the website (en-US grouping, explicit signs on P&L).
public enum Fmt {
    public static func money(_ v: Double?, currency: String = "USD", decimals: Int = 2, signed: Bool = false) -> String {
        guard let v, v.isFinite else { return "—" }
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = currency
        f.locale = Locale(identifier: "en_US")
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        let s = f.string(from: NSNumber(value: rounded(abs(v), decimals))) ?? "\(abs(v))"
        if v < 0 && rounded(abs(v), decimals) > 0 { return "−" + s }
        return signed && v > 0 ? "+" + s : s
    }

    public static func number(_ v: Double?, decimals: Int = 2) -> String {
        guard let v, v.isFinite else { return "—" }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        let s = f.string(from: NSNumber(value: rounded(abs(v), decimals))) ?? "\(abs(v))"
        return v < 0 && rounded(abs(v), decimals) > 0 ? "−" + s : s
    }

    /// 0.6214 → "62%". Nil stays "—" (never shown as 0%).
    public static func percent(fraction v: Double?, decimals: Int = 0) -> String {
        guard let v, v.isFinite else { return "—" }
        return number(v * 100, decimals: decimals) + "%"
    }

    /// -0.108 (already in percent) → "−0.11%", with a + for gains.
    public static func change(percent v: Double?) -> String {
        guard let v, v.isFinite else { return "—" }
        return (v > 0 ? "+" : "") + number(v, decimals: 2) + "%"
    }

    /// Rounds half away from zero before formatting, so every platform prints the same digits.
    static func rounded(_ v: Double, _ decimals: Int) -> Double {
        let p = pow(10, Double(decimals))
        return (v * p).rounded(.toNearestOrAwayFromZero) / p
    }

    public static func price(_ v: Double?, digits: Int) -> String { number(v, decimals: max(0, min(digits, 6))) }

    public static func ratio(_ v: Double?) -> String { number(v, decimals: 2) }

    /// "just now", "5 min ago", "3 h ago", "2 d ago", else a date.
    public static func relative(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "—" }
        let s = now.timeIntervalSince(date)
        if s < 0 {
            let m = Int(-s / 60)
            if m < 60 { return "in \(max(1, m)) min" }
            if m < 1440 { return "in \(m / 60) h" }
            return "in \(m / 1440) d"
        }
        if s < 60 { return "just now" }
        if s < 3600 { return "\(Int(s / 60)) min ago" }
        if s < 86_400 { return "\(Int(s / 3600)) h ago" }
        if s < 7 * 86_400 { return "\(Int(s / 86_400)) d ago" }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}
