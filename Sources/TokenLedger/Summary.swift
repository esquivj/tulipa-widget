import Foundation

/// Running sums over ledger rows. `outputUnmeasured` counts responses whose output the source never logged, so a total
/// that leaves them out says so.
public struct Totals: Codable, Hashable, Sendable {
    public var requests = 0
    public var input = 0
    public var output = 0
    public var cacheWrite = 0
    public var cacheRead = 0
    public var reasoning = 0
    public var outputUnmeasured = 0

    public init() {}

    /// Every token counted: fresh input, output, cache writes and cache reads. Reasoning is already inside output.
    public var all: Int { input + output + cacheWrite + cacheRead }

    public mutating func add(_ tokens: TokenCounts) {
        requests += 1
        input += tokens.input ?? 0
        output += tokens.output ?? 0
        cacheWrite += tokens.cacheWrite ?? 0
        cacheRead += tokens.cacheRead ?? 0
        reasoning += tokens.reasoning ?? 0
        if tokens.output == nil { outputUnmeasured += 1 }
    }
}

/// Everything the concepts and the numbers report read, bucketed in one time zone.
public struct Summary: Codable, Sendable {
    public struct Machine: Codable, Sendable {
        public var name: String
        public var rows: Int
        public var first: Date
        public var last: Date
    }

    public struct Day: Codable, Sendable {
        public var date: String
        public var sources: [String: Totals]
    }

    public struct Hour: Codable, Sendable {
        public var date: String
        public var hour: Int
        public var vendors: [String: Totals]
    }

    public struct Model: Codable, Sendable {
        public var model: String
        public var vendor: Vendor
        public var totals: Totals
    }

    public var timeZone: String
    public var through: Date?
    public var machines: [Machine]
    public var days: [Day]
    public var hours: [Hour]
    public var models: [Model]
    public var meter: [MeterSample]

    public init(rows: [LedgerRow], meter: [MeterSample], timeZone: TimeZone) {
        let clock = LocalClock(timeZone)
        self.timeZone = timeZone.identifier
        through = rows.map(\.time).max()

        machines = Dictionary(grouping: rows, by: \.machine).map { name, rows in
            Machine(name: name, rows: rows.count, first: rows.map(\.time).min()!, last: rows.map(\.time).max()!)
        }.sorted { $0.name < $1.name }

        var days: [String: [String: Totals]] = [:]
        var hours: [String: [String: Totals]] = [:]
        var models: [String: (Vendor, Totals)] = [:]
        for row in rows {
            let (date, hour) = clock.dayAndHour(row.time)
            days[date, default: [:]][row.source.rawValue, default: Totals()].add(row.tokens)
            hours["\(date) \(hour)", default: [:]][row.source.vendor.rawValue, default: Totals()].add(row.tokens)
            models[row.model, default: (row.source.vendor, Totals())].1.add(row.tokens)
        }
        self.days = days.map { Day(date: $0.key, sources: $0.value) }.sorted { $0.date < $1.date }
        self.hours = hours.map { key, vendors in
            let parts = key.split(separator: " ")
            return Hour(date: String(parts[0]), hour: Int(parts[1])!, vendors: vendors)
        }.sorted { ($0.date, $0.hour) < ($1.date, $1.hour) }
        self.models = models.map { Model(model: $0.key, vendor: $0.value.0, totals: $0.value.1) }
            .sorted { $0.totals.requests > $1.totals.requests }
        self.meter = meter
    }

    public func encoded() throws -> Data {
        try LedgerJSON.encoder().encode(self)
    }
}

/// Local calendar days and hours. Ledger times are UTC, and evening work in California lands on the next UTC day.
public struct LocalClock: Sendable {
    let calendar: Calendar
    public var timeZone: TimeZone { calendar.timeZone }

    public init(_ timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    public func dayAndHour(_ date: Date) -> (date: String, hour: Int) {
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        let day = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
        return (day, parts.hour!)
    }

    /// The moment `hour:minute` on a local `yyyy-MM-dd` day.
    public func time(on day: String, hour: Int, minute: Int = 0) -> Date {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        precondition(parts.count == 3, "a day is yyyy-MM-dd")
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour, minute: minute))!
    }

    /// `count` calendar days ending on `day`, oldest first. Daylight-saving days still count once.
    public func days(endingAt day: String, count: Int) -> [String] {
        let noon = time(on: day, hour: 12)
        return (0..<count).reversed().map { dayAndHour(calendar.date(byAdding: .day, value: -$0, to: noon)!).date }
    }
}
