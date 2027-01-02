import Foundation

/// JSON coding shared by the app and the tests. Dates are ISO-8601 strings, with or without fractional seconds.
public enum TreidifyJSON {
    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            if let s = try? c.decode(String.self) {
                if let date = parseDate(s) { return date }
                throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unrecognised date: \(s)")
            }
            // Some fields are Unix seconds.
            return Date(timeIntervalSince1970: try c.decode(Double.self))
        }
        return d
    }

    public static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }

    public static func parseDate(_ s: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: s) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let d = plain.date(from: s) { return d }
        let day = ISO8601DateFormatter()
        day.formatOptions = [.withFullDate]
        return day.date(from: s)
    }
}
