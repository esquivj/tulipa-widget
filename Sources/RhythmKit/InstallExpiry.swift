import Foundation

/// When this install stops launching. Free-team builds carry a 7-day profile, so the widget reads it from its own bundle
/// and says "Reinstall by …" before it goes dark.
public enum InstallExpiry {
    public static func read(bundle: Bundle = .main) -> Date? {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return parse(data)
    }

    /// A profile is a signed envelope around a property list; the list sits between its XML header and closing tag.
    static func parse(_ data: Data) -> Date? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil),
              let dictionary = plist as? [String: Any] else { return nil }
        return dictionary["ExpirationDate"] as? Date
    }

    /// The day to reinstall by, "Nov 6", in the profile's last two days: the same window in which the mini's reinstall
    /// job starts trying. Nil before then.
    public static func due(expires: Date?, asOf: Date, timeZone: TimeZone) -> String? {
        guard let expires, expires.timeIntervalSince(asOf) < 2 * 24 * 3600 else { return nil }
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US"))
        style.timeZone = timeZone
        return expires.formatted(style)
    }
}
