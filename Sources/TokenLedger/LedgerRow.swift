import Foundation

public enum Vendor: String, Codable, Sendable, CaseIterable {
    case anthropic
    case openAI = "openai"
    /// Grok. Its tools keep no token counts, so it appears only through its plan window.
    case xAI = "xai"
}

public enum Source: String, Codable, Sendable, CaseIterable, Comparable {
    case claudeCode = "claude-code"
    case claudeDesktop = "claude-desktop"
    case codex

    public var vendor: Vendor {
        switch self {
        case .claudeCode, .claudeDesktop: .anthropic
        case .codex: .openAI
        }
    }

    public static func < (lhs: Source, rhs: Source) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Token counts for one API response. A nil field is one the source doesn't measure, which is not the same as zero.
public struct TokenCounts: Codable, Hashable, Sendable {
    /// Input sent fresh, not counting cache reads or writes.
    public var input: Int?
    /// Everything the model wrote, reasoning included.
    public var output: Int?
    public var cacheWrite: Int?
    public var cacheRead: Int?
    /// The reasoning share of output, where the source reports it.
    public var reasoning: Int?

    public init(input: Int? = nil, output: Int? = nil, cacheWrite: Int? = nil, cacheRead: Int? = nil, reasoning: Int? = nil) {
        self.input = input
        self.output = output
        self.cacheWrite = cacheWrite
        self.cacheRead = cacheRead
        self.reasoning = reasoning
    }

    /// Two readings of one response combine field by field, keeping the larger, so order and repetition never change the result.
    public func joined(with other: TokenCounts) -> TokenCounts {
        TokenCounts(
            input: Self.larger(input, other.input),
            output: Self.larger(output, other.output),
            cacheWrite: Self.larger(cacheWrite, other.cacheWrite),
            cacheRead: Self.larger(cacheRead, other.cacheRead),
            reasoning: Self.larger(reasoning, other.reasoning)
        )
    }

    private static func larger(_ a: Int?, _ b: Int?) -> Int? {
        switch (a, b) {
        case let (a?, b?): max(a, b)
        case let (a?, nil): a
        case let (nil, b?): b
        case (nil, nil): nil
        }
    }
}

/// One API response, from one machine's logs.
public struct LedgerRow: Codable, Hashable, Sendable {
    /// The vendor's own response id: Claude's `message.id`, Codex's `response_id`.
    public var id: String
    public var machine: String
    public var source: Source
    public var time: Date
    public var model: String
    public var tokens: TokenCounts

    public init(id: String, machine: String, source: Source, time: Date, model: String, tokens: TokenCounts) {
        self.id = id
        self.machine = machine
        self.source = source
        self.time = time
        self.model = model
        self.tokens = tokens
    }

    /// Two copies of one response, from different files or machines, become one row. The result doesn't depend on order.
    public func joined(with other: LedgerRow) -> LedgerRow {
        precondition(id == other.id, "only copies of the same response join")
        return LedgerRow(
            id: id,
            machine: min(machine, other.machine),
            source: min(source, other.source),
            time: min(time, other.time),
            model: min(model, other.model),
            tokens: tokens.joined(with: other.tokens)
        )
    }
}

public enum Ledger {
    /// Collapses every copy of a response into one row and sorts by time, then id.
    public static func merge(_ rows: some Sequence<LedgerRow>) -> [LedgerRow] {
        var byID: [String: LedgerRow] = [:]
        for row in rows {
            byID[row.id] = byID[row.id].map { $0.joined(with: row) } ?? row
        }
        return byID.values.sorted { ($0.time, $0.id) < ($1.time, $1.id) }
    }
}
