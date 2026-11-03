import Foundation
import TokenLedger
import LedgerCollector

let arguments = Array(CommandLine.arguments.dropFirst())

func value(_ flag: String) -> String? {
    guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
    return arguments[index + 1]
}

func say(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func fail(_ message: String) -> Never {
    say(message)
    exit(1)
}

let usage = """
    ledger collect --machine NAME [--until ISO8601] [--days N] [--cache PATH] [--out PATH]
    ledger merge FILE... [--out PATH]
    ledger limits                          (each tool's plan windows, read from the tool now)
    ledger summary FILE... [--tz ZONE] [--out PATH]
    ledger check-git REPO --ledger FILE [--tz ZONE]
    ledger fixtures [--summary PATH] [--out DIR]
    ledger publish --machine NAME [--expect a,b] [--days N] [--folder DIR] [--as-of ISO8601] [--tz ZONE]
        (first fetches each other Mac's ledger named in DIR/feeds.json, and keeps its own cache in DIR/cache)
    --days N reads only the logs touched in the last N days; --cache keeps each file's yield so unchanged ones aren't read again
    """

var zone: TimeZone {
    guard let name = value("--tz") else { return .current }
    guard let zone = TimeZone(identifier: name) else { fail("unknown time zone \(name)") }
    return zone
}

/// `--days N`: only the logs touched in the last N days.
var since: Date? {
    guard let text = value("--days") else { return nil }
    guard let days = Double(text), days > 0 else { fail("--days wants a number of days, got \(text)") }
    return Date.now.addingTimeInterval(-days * 86_400)
}

/// Lines from git, run with the given time zone so `format-local` dates come out in it.
func git(_ repo: URL, _ arguments: [String], timeZone: TimeZone) throws -> [String] {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/git")
    process.arguments = ["-C", repo.path] + arguments
    process.environment = ProcessInfo.processInfo.environment.merging(["TZ": timeZone.identifier]) { $1 }
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
}

func percent(_ part: Int, of whole: Int) -> String {
    String(format: "%.2f%%", whole == 0 ? 0 : 100 * Double(part) / Double(whole))
}

/// The arguments after the command that aren't flags or flag values.
var files: [URL] {
    var urls: [URL] = []
    var skipNext = false
    for argument in arguments.dropFirst() {
        if skipNext { skipNext = false; continue }
        if argument.hasPrefix("--") { skipNext = true; continue }
        urls.append(URL(filePath: argument))
    }
    return urls
}

switch arguments.first {
case "collect":
    guard let machine = value("--machine") else { fail(usage) }
    var until: Date?
    if let text = value("--until") {
        guard let parsed = Timestamp.parse(text) else { fail("--until wants an ISO 8601 time, got \(text)") }
        until = parsed
    }
    let out = URL(filePath: value("--out") ?? "data/ledger-\(machine).jsonl")
    let clock = ContinuousClock()
    let start = clock.now
    let (rows, report) = try Collector(machine: machine, until: until, since: since, cache: value("--cache").map { URL(filePath: $0) }).collect()
    try LedgerFile.write(rows, to: out)
    for source in Source.allCases {
        say("\(source.rawValue): \(report.files[source] ?? 0) files, \(report.rows[source] ?? 0) responses")
    }
    for (reason, count) in report.skipped.sorted(by: { $0.key < $1.key }) {
        say("skipped \(count) lines: \(reason)")
    }
    say("wrote \(rows.count) rows to \(out.path) in \(clock.now - start)")
case "merge":
    guard !files.isEmpty else { fail(usage) }
    let out = URL(filePath: value("--out") ?? "data/ledger.jsonl")
    let rows = try files.flatMap { try LedgerFile.read($0) }
    try LedgerFile.write(rows, to: out)
    let merged = try LedgerFile.read(out)
    let machines = Dictionary(grouping: merged, by: \.machine).mapValues(\.count)
    say("merged \(rows.count) rows from \(files.count) files into \(merged.count): \(machines.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
case "limits":
    let now = Date.now
    let readings: [(String, [MeterSample])] = [
        ("Claude (Anthropic's usage endpoint)", await Limits.claude(now: now)),
        ("Codex (its newest session log)", Limits.codex(sessions: Collector(machine: "local").codex)),
        ("Grok (the Grok CLI's billing)", Limits.grok(now: now)),
    ]
    for (source, samples) in readings {
        say(source + ":")
        if samples.isEmpty { say("  nothing read") }
        for sample in samples {
            say("  \(sample.window): \(Int(sample.usedPercent.rounded()))% used, resets \(sample.resetsAt.map(Timestamp.format) ?? "unknown"), read \(Timestamp.format(sample.time))")
        }
    }
case "summary":
    guard !files.isEmpty else { fail(usage) }
    let rows = Ledger.merge(try files.flatMap { try LedgerFile.read($0) })
    let summary = Summary(rows: rows, meter: MeterHistory.read(Publisher.defaultFolder.appending(path: "meters.jsonl")), timeZone: zone)
    let out = URL(filePath: value("--out") ?? "data/summary.json")
    try summary.encoded().write(to: out, options: .atomic)
    say("wrote \(summary.days.count) days, \(summary.hours.count) active hours, \(summary.models.count) models and \(summary.meter.count) meter samples in \(summary.timeZone) to \(out.path)")
case "check-git":
    guard let repo = files.first, let ledgerPath = value("--ledger") else { fail(usage) }
    let rows = try LedgerFile.read(URL(filePath: ledgerPath))
    guard let first = rows.map(\.time).min(), let last = rows.map(\.time).max() else { fail("empty ledger") }
    let commits = try git(repo, ["log", "--all", "--no-merges", "--date=format-local:%H", "--format=%at %ad"], timeZone: zone)
        .compactMap { line -> (time: Double, hour: Int)? in
            let parts = line.split(separator: " ")
            guard parts.count == 2, let time = Double(parts[0]), let hour = Int(parts[1]) else { return nil }
            return (time, hour)
        }
        .filter { $0.time >= first.timeIntervalSince1970 && $0.time <= last.timeIntervalSince1970 }
    let start = commits.map(\.time).min().map { max($0, first.timeIntervalSince1970) } ?? first.timeIntervalSince1970
    let bins = Int((last.timeIntervalSince1970 - start) / 3600) + 1
    var ledgerByHour = [Double](repeating: 0, count: bins)
    var commitsByHour = [Double](repeating: 0, count: bins)
    for row in rows where row.time.timeIntervalSince1970 >= start {
        ledgerByHour[Int((row.time.timeIntervalSince1970 - start) / 3600)] += 1
    }
    for commit in commits { commitsByHour[Int((commit.time - start) / 3600)] += 1 }
    let absolute = Alignment.bestLag(ledgerByHour, commitsByHour, lags: -12...12)
    say("\(commits.count) commits and \(rows.filter { $0.time.timeIntervalSince1970 >= start }.count) responses over \(bins) hours from the first commit")
    say("absolute hours: best lag \(absolute.lag) h (r \(String(format: "%.2f", absolute.scores[absolute.lag]!))), r at 0 h \(String(format: "%.2f", absolute.scores[0]!)), at -7 h \(String(format: "%.2f", absolute.scores[-7]!)), at +7 h \(String(format: "%.2f", absolute.scores[7]!))")

    let clock = LocalClock(zone)
    var ledgerByClock = [Double](repeating: 0, count: 24)
    var commitsByClock = [Double](repeating: 0, count: 24)
    for row in rows where row.time.timeIntervalSince1970 >= start { ledgerByClock[clock.dayAndHour(row.time).hour] += 1 }
    for commit in commits { commitsByClock[commit.hour] += 1 }
    let local = Alignment.bestLag(ledgerByClock, commitsByClock, lags: -11...12, circular: true)
    say("local hour of day (ledger's calendar vs git's format-local, \(zone.identifier)): best lag \(local.lag) h (r \(String(format: "%.2f", local.scores[local.lag]!))), r at 0 h \(String(format: "%.2f", local.scores[0]!)), at -7 h \(String(format: "%.2f", local.scores[-7]!)), at +7 h \(String(format: "%.2f", local.scores[7]!))")
case "fixtures":
    let summary = try LedgerJSON.decoder().decode(Summary.self, from: Data(contentsOf: URL(filePath: value("--summary") ?? "data/summary.json")))
    let out = URL(filePath: value("--out") ?? "data/fixtures")
    let clock = LocalClock(TimeZone(identifier: summary.timeZone) ?? .current)
    let tokens = { (day: Summary.Day) in day.sources.values.reduce(0) { $0 + $1.all } }
    let codex = { (day: Summary.Day) in day.sources[Source.codex.rawValue]?.all ?? 0 }
    guard let last = summary.days.last?.date, let through = summary.through,
          let busiest = summary.days.max(by: { tokens($0) < tokens($1) }) else { fail("empty summary") }
    let month = Set(clock.days(endingAt: last, count: 30))
    let recent = summary.days.filter { month.contains($0.date) }.sorted { tokens($0) < tokens($1) }
    let typical = recent[recent.count / 2].date
    let mostCodex = recent.filter { codex($0) > 0 }.max { Double(codex($0)) / Double(tokens($0)) < Double(codex($1)) / Double(tokens($1)) }
    let active = Set(summary.days.map(\.date))
    let empty = clock.days(endingAt: last, count: 30).first { !active.contains($0) }
    var picks: [(String, String, Date, [String])] = [
        ("0-today", last, through, ["mini"]),
        ("1-busiest", busiest.date, clock.time(on: busiest.date, hour: 21), ["mini"]),
        ("2-typical", typical, clock.time(on: typical, hour: 21), ["mini"]),
        ("5-macbook-silent", typical, clock.time(on: typical, hour: 21), ["macbook", "mini"]),
    ]
    if let empty { picks.append(("3-empty", empty, clock.time(on: empty, hour: 21), ["mini"])) }
    if let mostCodex { picks.append(("6-most-codex", mostCodex.date, clock.time(on: mostCodex.date, hour: 21), ["mini"])) }
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let encoder = LedgerJSON.encoder()
    for (name, day, asOf, machines) in picks.sorted(by: { $0.0 < $1.0 }) {
        var snapshot = WidgetSnapshot(summary: summary, day: day, asOf: asOf, expectedMachines: machines)
        if name.hasSuffix("silent") {
            // The MacBook's ledger now reaches past this day, so its last report is set back to the evening before.
            let evening = clock.time(on: clock.days(endingAt: day, count: 2)[0], hour: 22)
            snapshot.machines = snapshot.machines.map { $0.name == "macbook" ? WidgetSnapshot.Machine(name: $0.name, lastReport: evening) : $0 }
        }
        try encoder.encode(snapshot).write(to: out.appending(path: "\(name).json"), options: .atomic)
        say("\(name): \(day) as of \(Timestamp.format(asOf)), \(TokenCount.short(snapshot.today.total)) tokens, \(snapshot.today.share))")
    }
case "publish":
    guard let machine = value("--machine") else { fail(usage) }
    let folder = value("--folder").map { URL(filePath: $0) } ?? Publisher.defaultFolder
    // To the millisecond, as the history writes it: a reading stamped with asOf must not read back a hair after it.
    var asOf = Timestamp.parse(Timestamp.format(.now)) ?? .now
    if let text = value("--as-of") {
        guard let parsed = Timestamp.parse(text) else { fail("--as-of wants an ISO 8601 time, got \(text)") }
        asOf = parsed
    }
    let feeds: [LedgerFeed]
    do {
        feeds = try LedgerFeed.load(folder.appending(path: "feeds.json"))
    } catch {
        fail("feeds.json: \(error)")
    }
    let publisher = Publisher(
        collector: Collector(machine: machine, since: since, cache: folder.appending(path: "cache/collect-\(machine).json")),
        ledgers: folder.appending(path: "ledgers"),
        publish: folder.appending(path: "public"),
        expectedMachines: (value("--expect") ?? machine).split(separator: ",").map(String.init),
        timeZone: zone,
        history: folder.appending(path: "meters.jsonl"),
        feeds: feeds
    )
    for (name, outcome) in await publisher.fetchFeeds() {
        switch outcome {
        case .stored(let rows, let collected):
            say("\(name): fetched \(rows) rows, collected \(collected.map(Timestamp.format) ?? "at an unknown time")")
        case .kept(let reason):
            say("\(name): kept the last copy (\(reason))")
        }
    }
    // Stamped with the publish time: a reading newer than asOf would be left out of this snapshot. A replayed --as-of
    // reads nothing, since today's windows don't belong to that time.
    let readings = value("--as-of") == nil ? await publisher.readLimits(now: asOf) : []
    let read = Dictionary(grouping: readings) { $0.vendor.rawValue }.mapValues { $0.map { "\($0.window) \(Int($0.usedPercent.rounded()))%" }.joined(separator: ", ") }
    say("limits: " + Vendor.allCases.map { "\($0.rawValue) \(read[$0.rawValue] ?? "not read")" }.joined(separator: "; "))
    let snapshot = try publisher.run(asOf: asOf)
    say("published \(snapshot.date) as of \(Timestamp.format(asOf)): \(TokenCount.short(snapshot.today.total)) tokens, \(snapshot.today.share), machines \(snapshot.machines.map(\.name).joined(separator: ", ")), to \(folder.appending(path: "public/snapshot.json").path)")
default:
    fail(usage)
}
