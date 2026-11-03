import Foundation
import TokenLedger

/// Codex rollouts. Each API response writes one `token_usage_record` with its own `response_id`.
/// The running `token_count` totals skip some responses (they missed three context-compaction calls on Sep 22),
/// so the per-response records are the source. Codex Desktop writes no records at all, only the running totals, so for
/// its rollouts the totals are the source.
enum CodexLog {
    static let recordMarker = Data(#""token_usage_record""#.utf8)
    static let contextMarker = Data(#""turn_context""#.utf8)
    static let runningMarker = Data(#""token_count""#.utf8)

    struct Line: Decodable {
        let type: String
        let timestamp: String?
        let payload: Payload?

        struct Payload: Decodable {
            let type: String?
            let model: String?
            let responseID: String?
            let usage: Usage?
            let info: Info?

            enum CodingKeys: String, CodingKey {
                case type, model, usage, info
                case responseID = "response_id"
            }
        }

        struct Info: Decodable {
            let total: Running?
            let last: Running?

            enum CodingKeys: String, CodingKey {
                case total = "total_token_usage"
                case last = "last_token_usage"
            }
        }

        /// OpenAI counts cached and cache-write tokens inside input, and reasoning inside output.
        struct Usage: Decodable {
            let input: Int
            let cached: Int?
            let cacheWrite: Int?
            let output: Int
            let reasoning: Int?

            enum CodingKeys: String, CodingKey {
                case input = "input_tokens"
                case cached = "cached_input_tokens"
                case cacheWrite = "cache_write_input_tokens"
                case output = "output_tokens"
                case reasoning = "reasoning_output_tokens"
            }

            var tokens: TokenCounts {
                let cached = cached ?? 0
                let cacheWrite = cacheWrite ?? 0
                return TokenCounts(
                    input: max(0, input - cached - cacheWrite),
                    output: output,
                    cacheWrite: cacheWrite,
                    cacheRead: cached,
                    reasoning: reasoning
                )
            }
        }
    }

    /// A `token_count` event's running totals for the session, or the turn it last added. Fields an event leaves out
    /// count as zero.
    struct Running: Decodable {
        var input = 0
        var cached = 0
        var cacheWrite = 0
        var output = 0
        var reasoning = 0
        var total = 0

        enum CodingKeys: String, CodingKey {
            case input = "input_tokens"
            case cached = "cached_input_tokens"
            case cacheWrite = "cache_write_input_tokens"
            case output = "output_tokens"
            case reasoning = "reasoning_output_tokens"
            case total = "total_tokens"
        }

        init() {}

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            input = try values.decodeIfPresent(Int.self, forKey: .input) ?? 0
            cached = try values.decodeIfPresent(Int.self, forKey: .cached) ?? 0
            cacheWrite = try values.decodeIfPresent(Int.self, forKey: .cacheWrite) ?? 0
            output = try values.decodeIfPresent(Int.self, forKey: .output) ?? 0
            reasoning = try values.decodeIfPresent(Int.self, forKey: .reasoning) ?? 0
            total = try values.decodeIfPresent(Int.self, forKey: .total) ?? 0
        }

        static func - (later: Running, earlier: Running) -> Running {
            var added = Running()
            added.input = later.input - earlier.input
            added.cached = later.cached - earlier.cached
            added.cacheWrite = later.cacheWrite - earlier.cacheWrite
            added.output = later.output - earlier.output
            added.reasoning = later.reasoning - earlier.reasoning
            added.total = later.total - earlier.total
            return added
        }

        var fields: [Int] { [input, cached, cacheWrite, output, reasoning, total] }

        /// Counted the way a record is: cached and cache-write tokens come out of input, reasoning stays inside output.
        var tokens: TokenCounts {
            TokenCounts(input: max(0, input - cached - cacheWrite), output: output, cacheWrite: cacheWrite, cacheRead: cached, reasoning: reasoning)
        }
    }

    /// The rows in one rollout file. A record takes the model of the turn context before it, or the file's first one.
    /// A rollout with no records becomes one row per rise in its running totals, keyed by its session and the total it
    /// reached. A repeated total adds nothing, and the first event counts only its own last turn, so a resumed session
    /// never counts its history again.
    static func rows(in data: Data, machine: String, session: String, decoder: JSONDecoder) -> (rows: [LedgerRow], unreadable: Int) {
        var lines: [Line] = []
        var unreadable = 0
        for bytes in Lines(data) where bytes.range(of: recordMarker) != nil || bytes.range(of: contextMarker) != nil || bytes.range(of: runningMarker) != nil {
            if let line = try? decoder.decode(Line.self, from: bytes) { lines.append(line) } else { unreadable += 1 }
        }
        let hasRecords = lines.contains { $0.type == "token_usage_record" }
        var model = lines.first { $0.type == "turn_context" }?.payload?.model ?? "unknown"
        var previous: Running?
        var rows: [LedgerRow] = []
        for line in lines {
            if line.type == "turn_context", let next = line.payload?.model {
                model = next
                continue
            }
            guard let payload = line.payload, let stamp = line.timestamp, let time = Timestamp.parse(stamp) else { continue }
            if hasRecords {
                guard line.type == "token_usage_record", let id = payload.responseID, let usage = payload.usage else { continue }
                rows.append(LedgerRow(id: id, machine: machine, source: .codex, time: time, model: model, tokens: usage.tokens))
            } else if payload.type == "token_count", let total = payload.info?.total {
                var added = previous.map { total - $0 } ?? payload.info?.last ?? total
                if added.fields.contains(where: { $0 < 0 }) { added = payload.info?.last ?? Running() }
                previous = total
                guard added.fields.contains(where: { $0 > 0 }) else { continue }
                rows.append(LedgerRow(id: "\(session)#\(total.total)", machine: machine, source: .codex, time: time, model: model, tokens: added.tokens))
            }
        }
        return (rows, unreadable)
    }
}
