import Foundation

/// Everything the widget draws, small enough to fetch on every refresh. Built on the hub from every Mac's ledger; the
/// widget only reads it. Tokens are everything a response reports: fresh input, output, cache writes and cache reads.
public struct WidgetSnapshot: Codable, Hashable, Sendable {
    public enum Brand: Hashable, Sendable {
        case claude
        case codex
    }

    /// One hour's tokens, Claude's and Codex's apart.
    public struct Hour: Codable, Hashable, Sendable {
        public var claude: Int
        public var codex: Int

        public init(claude: Int, codex: Int) {
            self.claude = claude
            self.codex = codex
        }

        public static let quiet = Hour(claude: 0, codex: 0)

        public var total: Int { claude + codex }
        /// Who did more of the hour's work. It colors the hour's petal and heat cell; a tie goes to Claude.
        public var brand: Brand { codex > claude ? .codex : .claude }
    }

    public struct Day: Codable, Hashable, Sendable {
        public var date: String
        public var hours: [Hour]
        /// Grok's weekly limit used in each hour, in percent of the week, from the hub's own readings. Grok's tools keep
        /// no token counts, so this is the only measure of its hours; empty before the hub had any.
        public var grok: [Double]

        public init(date: String, hours: [Hour], grok: [Double] = []) {
            self.date = date
            self.hours = hours
            self.grok = grok
        }

        public var claude: Int { hours.reduce(0) { $0 + $1.claude } }
        public var codex: Int { hours.reduce(0) { $0 + $1.codex } }
        public var total: Int { claude + codex }

        /// Who did most of the day's work, and how much of it: "all" or "58%" and the brand, nil on a quiet day. Under
        /// half a percent of the day counts as none.
        public var lead: (amount: String, brand: Brand)? {
            guard total > 0 else { return nil }
            let codexShare = Double(codex) / Double(total)
            if codexShare < 0.005 { return ("all", .claude) }
            if codexShare > 0.995 { return ("all", .codex) }
            return codexShare < 0.5 ? ("\(Int(((1 - codexShare) * 100).rounded()))%", .claude) : ("\(Int((codexShare * 100).rounded()))%", .codex)
        }

        /// Who did the day's work, in words: "all Claude", "58% Codex", "quiet". Coral and green alone fail the
        /// color-blind check in light mode, so these words, or the lead's mark, go wherever the colors do.
        public var share: String {
            guard let lead else { return "quiet" }
            return "\(lead.amount) \(lead.brand == .claude ? "Claude" : "Codex")"
        }

        /// The hour with the most tokens, or nil on a quiet day. A tie goes to the earlier hour.
        public var peakHour: Int? {
            guard total > 0 else { return nil }
            return hours.indices.max { (hours[$0].total, -$0) < (hours[$1].total, -$1) }
        }
    }

    public struct Machine: Codable, Hashable, Sendable {
        public var name: String
        public var lastReport: Date?

        public init(name: String, lastReport: Date?) {
            self.name = name
            self.lastReport = lastReport
        }
    }

    public init(date: String, timeZone: String, asOf: Date, days: [Day], typicalDay: [Double], fullPetal: Int, heatCuts: [Int],
                limits: [MeterSample] = [], machines: [Machine]) {
        self.date = date
        self.timeZone = timeZone
        self.asOf = asOf
        self.days = days
        self.typicalDay = typicalDay
        self.fullPetal = fullPetal
        self.heatCuts = heatCuts
        self.limits = limits
        self.machines = machines
    }

    public var date: String
    public var timeZone: String
    public var asOf: Date
    /// The seven days ending today, oldest first, including days with no activity.
    public var days: [Day]
    /// The typical day: mean tokens per hour over the active days in the 29 days before this one.
    public var typicalDay: [Double]
    /// A petal reaches the rim at this many tokens in an hour: the month's 90th-percentile active hour, so a busy day
    /// fills the dial and only the odd extreme hour is cut short.
    public var fullPetal: Int
    /// Where the heatmap gets stronger: the month's 20th, 40th, 60th, 80th and 95th-percentile active hours.
    public var heatCuts: [Int]
    /// Each tool's weekly window as last read at `asOf`, by vendor. Each comes from the tool itself, and its `time` says
    /// how old it is. Claude's 5-hour window is no longer kept.
    public var limits: [MeterSample]
    public var machines: [Machine]

    public var today: Day {
        days.last { $0.date == date } ?? Day(date: date, hours: Array(repeating: .quiet, count: 24))
    }

    /// An hour's heat level: 0 with no tokens, then 1 to 6, one more for each cut it passes.
    public func level(_ tokens: Int) -> Int {
        tokens <= 0 ? 0 : 1 + heatCuts.filter { tokens > $0 }.count
    }

    /// Machines that haven't reported since the day began, so the widget can say whose numbers are missing.
    public func silentMachines(clock: LocalClock) -> [String] {
        machines.filter { machine in
            guard let last = machine.lastReport else { return true }
            return clock.dayAndHour(last).date < date
        }.map(\.name)
    }
}

extension WidgetSnapshot {
    /// The snapshot for `day` as it stood at `asOf`. `expectedMachines` names every Mac that should be reporting, so one
    /// that never has shows up as silent instead of disappearing. `reports` says when each Mac last collected its ledger,
    /// which counts as reporting even on a day it made no requests.
    public init(summary: Summary, day: String, asOf: Date, expectedMachines: [String], reports: [String: Date] = [:]) {
        let zone = TimeZone(identifier: summary.timeZone) ?? .current
        let clock = LocalClock(zone)
        let quiet = Array(repeating: Hour.quiet, count: 24)
        var byDay: [String: [Hour]] = [:]
        for hour in summary.hours {
            byDay[hour.date, default: quiet][hour.hour] = Hour(
                claude: hour.vendors[Vendor.anthropic.rawValue]?.all ?? 0,
                codex: hour.vendors[Vendor.openAI.rawValue]?.all ?? 0
            )
        }
        let month = clock.days(endingAt: day, count: 30)
        let busy = month.flatMap { (byDay[$0] ?? quiet).map(\.total) }.filter { $0 > 0 }.sorted()
        let percentile = { (fraction: Double) in busy.isEmpty ? 1 : busy[Int(fraction * Double(busy.count - 1))] }
        let active = month.dropLast().filter { (byDay[$0] ?? quiet).contains { $0.total > 0 } }

        let readings = summary.meter.filter { $0.time <= asOf && $0.window == "weekly" }
        let limits = Dictionary(grouping: readings, by: \.vendor)
            .compactMap { $0.value.max { $0.time < $1.time } }
            .sorted { $0.vendor.rawValue < $1.vendor.rawValue }
        let grokReadings = readings.filter { $0.vendor == .xAI && $0.window == "weekly" }
        let grok = Self.grokHours(grokReadings, clock: clock)
        // Days before the first Grok reading weren't measured, which isn't the same as no use.
        let grokSince = grokReadings.map(\.time).min().map { clock.dayAndHour($0).date }
        let grokDay = { (date: String) in grokSince.map { date >= $0 } == true ? grok[date] ?? Array(repeating: 0, count: 24) : [] }
        let lastReports = Dictionary(uniqueKeysWithValues: summary.machines.map { ($0.name, $0.last) })

        self.init(
            date: day,
            timeZone: zone.identifier,
            asOf: asOf,
            days: clock.days(endingAt: day, count: 7).map { Day(date: $0, hours: byDay[$0] ?? quiet, grok: grokDay($0)) },
            typicalDay: (0..<24).map { hour in
                active.isEmpty ? 0 : Double(active.reduce(0) { $0 + (byDay[$1]?[hour].total ?? 0) }) / Double(active.count)
            },
            fullPetal: max(1, percentile(0.9)),
            heatCuts: [0.2, 0.4, 0.6, 0.8, 0.95].map(percentile),
            limits: limits,
            machines: expectedMachines.sorted().map { name in
                Machine(name: name, lastReport: [reports[name], lastReports[name]].compactMap { $0 }.max())
            }
        )
    }
}

extension WidgetSnapshot {
    /// Each local day's rise in Grok's weekly limit, hour by hour, from consecutive readings. A rise counts in the hour of
    /// the reading that shows it. When the window resets between two readings, the later one's whole use is new.
    static func grokHours(_ readings: [MeterSample], clock: LocalClock) -> [String: [Double]] {
        let sorted = readings.sorted { $0.time < $1.time }
        var byDay: [String: [Double]] = [:]
        for (earlier, later) in zip(sorted, sorted.dropFirst()) {
            let rise = later.resetsAt == earlier.resetsAt ? later.usedPercent - earlier.usedPercent : later.usedPercent
            guard rise > 0 else { continue }
            let (date, hour) = clock.dayAndHour(later.time)
            byDay[date, default: Array(repeating: 0, count: 24)][hour] += rise
        }
        return byDay
    }
}
