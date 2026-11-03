import Foundation
import TokenLedger

/// Claude Code and Claude Desktop transcripts. Both write one line per content block, each repeating the response's usage,
/// and resumed sessions copy earlier lines into new files, so every response appears several times.
enum ClaudeLog {
    static let marker = Data(#""usage":{"#.utf8)

    struct Line: Decodable {
        let type: String?
        let timestamp: String?
        /// Claude Desktop's audit lines carry their time here instead of `timestamp`.
        let auditTimestamp: String?
        let message: Message?

        enum CodingKeys: String, CodingKey {
            case type, timestamp, message
            case auditTimestamp = "_audit_timestamp"
        }

        struct Message: Decodable {
            let id: String?
            let model: String?
            let stopReason: String?
            let usage: Usage?

            enum CodingKeys: String, CodingKey {
                case id, model, usage
                case stopReason = "stop_reason"
            }
        }

        struct Usage: Decodable {
            let input: Int?
            let output: Int?
            let cacheWrite: Int?
            let cacheRead: Int?

            enum CodingKeys: String, CodingKey {
                case input = "input_tokens"
                case output = "output_tokens"
                case cacheWrite = "cache_creation_input_tokens"
                case cacheRead = "cache_read_input_tokens"
            }
        }
    }

    /// One line's view of a response. Only a line with a stop reason saw the response finish, so only its output is final.
    struct Reading: Codable {
        let id: String
        let source: Source
        let time: Date
        let model: String
        let tokens: TokenCounts
        let isFinal: Bool
    }

    enum Skip: String, CaseIterable {
        case synthetic = "synthetic message"
        case noTime = "no timestamp"
        case notAResponse = "not an assistant response"
        case unreadable = "unreadable line"
    }

    static func reading(from bytes: Data, source: Source, decoder: JSONDecoder) -> Result<Reading, SkipError> {
        guard let line = try? decoder.decode(Line.self, from: bytes) else { return .failure(SkipError(.unreadable)) }
        guard line.type == "assistant", let message = line.message, let id = message.id, let usage = message.usage else {
            return .failure(SkipError(.notAResponse))
        }
        let model = message.model ?? "unknown"
        guard model != "<synthetic>" else { return .failure(SkipError(.synthetic)) }
        guard let stamp = line.timestamp ?? line.auditTimestamp, let time = Timestamp.parse(stamp) else {
            return .failure(SkipError(.noTime))
        }
        let tokens = TokenCounts(input: usage.input, output: usage.output, cacheWrite: usage.cacheWrite, cacheRead: usage.cacheRead)
        return .success(Reading(id: id, source: source, time: time, model: model, tokens: tokens, isFinal: message.stopReason != nil))
    }

    struct SkipError: Error {
        let reason: Skip
        init(_ reason: Skip) { self.reason = reason }
    }

    /// Every reading of one response becomes one row. Output only grows while a response streams, so the largest reading is the
    /// final one. A response that never logged a final line keeps its input and cache counts and leaves output unmeasured,
    /// because its largest output is still a stream-start snapshot.
    static func row(from readings: [Reading], machine: String) -> LedgerRow {
        var tokens = readings.dropFirst().reduce(readings[0].tokens) { $0.joined(with: $1.tokens) }
        if !readings.contains(where: \.isFinal) { tokens.output = nil }
        return LedgerRow(
            id: readings[0].id,
            machine: machine,
            source: readings.map(\.source).min()!,
            time: readings.map(\.time).min()!,
            model: readings.map(\.model).min()!,
            tokens: tokens
        )
    }
}
