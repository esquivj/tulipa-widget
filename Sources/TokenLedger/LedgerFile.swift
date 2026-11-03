import Foundation

/// A machine's ledger on disk: one JSON row per line, sorted, with stable key order, so the same rows always give the same bytes.
public enum LedgerFile {
    public static func encode(_ rows: [LedgerRow]) throws -> Data {
        let encoder = LedgerJSON.encoder()
        var data = Data()
        for row in Ledger.merge(rows) {
            data.append(try encoder.encode(row))
            data.append(0x0A)
        }
        return data
    }

    public static func decode(_ data: Data) throws -> [LedgerRow] {
        let decoder = LedgerJSON.decoder()
        return try Lines(data).map { try decoder.decode(LedgerRow.self, from: $0) }
    }

    public static func read(_ url: URL) throws -> [LedgerRow] {
        try decode(Data(contentsOf: url))
    }

    /// Writes beside the target and renames into place, so a crash never leaves half a ledger.
    public static func write(_ rows: [LedgerRow], to url: URL) throws {
        let data = try encode(rows)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        try data.write(to: temp)
        _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
    }
}

/// The one JSON style for everything this package writes: sorted keys, and times to the exact millisecond.
public enum LedgerJSON {
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Timestamp.format(date))
        }
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = Timestamp.parse(text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad time \(text)"))
            }
            return date
        }
        return decoder
    }
}

public enum Timestamp {
    private static let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let withoutFraction = Date.ISO8601FormatStyle()

    public static func parse(_ text: String) -> Date? {
        (try? Date(text, strategy: withFraction)) ?? (try? Date(text, strategy: withoutFraction))
    }

    /// Writes the nearest millisecond exactly. The ISO 8601 style truncates fractions, and a parsed time sits a hair
    /// below its millisecond, so formatting with it loses a millisecond on every write.
    public static func format(_ date: Date) -> String {
        let millis = Int64((date.timeIntervalSince1970 * 1000).rounded())
        let (seconds, fraction) = millis.quotientAndRemainder(dividingBy: 1000)
        let whole = Date(timeIntervalSince1970: TimeInterval(seconds)).formatted(withoutFraction)
        return whole.dropLast() + "." + String(String(fraction + 1000).dropFirst()) + "Z"
    }
}

/// The non-empty lines of a JSONL file, as slices of the original bytes.
package struct Lines: Sequence {
    let data: Data

    package init(_ data: Data) { self.data = data }

    package func makeIterator() -> some IteratorProtocol<Data> {
        data.split(separator: 0x0A, omittingEmptySubsequences: true).makeIterator()
    }
}
