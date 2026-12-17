import Foundation

/// The one rule for server dates, shared by the apps (TodoCore) and the Mac runner (TodoRunner).
public enum ISODate {
    /// ISO 8601 with a zone, with or without milliseconds. Fraction first: the plain formatter may accept a fractional
    /// string and silently drop the fraction (message order needs milliseconds).
    public static func parse(_ text: String) -> Date? {
        formatter(milliseconds: true).date(from: text) ?? formatter(milliseconds: false).date(from: text)
    }

    /// UTC, e.g. `2026-12-14T10:00:00Z`; with `milliseconds` `2026-12-14T10:00:00.123Z`.
    public static func string(_ date: Date, milliseconds: Bool = false) -> String {
        formatter(milliseconds: milliseconds).string(from: date)
    }

    private static func formatter(milliseconds: Bool) -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        if milliseconds { f.formatOptions.insert(.withFractionalSeconds) }
        return f
    }
}

extension JSONDecoder.DateDecodingStrategy {
    public static var serverDate: Self {
        .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = ISODate.parse(text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad date \(text)"))
        }
    }
}
