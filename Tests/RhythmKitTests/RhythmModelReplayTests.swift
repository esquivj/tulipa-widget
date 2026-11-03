import Foundation
import Testing
import TokenLedger
@testable import RhythmKit

/// The widget's TLA+ model replayed through the real code. `docs/statechart/RhythmWidget.graph.json` is TLC's
/// state graph of `docs/statechart/RhythmWidget.tla`: every state the model can reach, and every step between them. For
/// each step the test starts a phone from nothing, drives RhythmKit along the shortest run that reaches the step's first
/// state on a real clock, and takes the step. After every step it reads what the code shows in the model's variables
/// (`ReplayPhone.observed`), then checks that it's the state the model says and that Juan's three rules hold on it.
/// `scripts/verify-widget.sh` checks the graph is TLC's before it runs this.
struct RhythmModelReplayTests {
    @Test func `every step the model allows, taken by the real code, shows what the model says and keeps Juan's rules`() async throws {
        let graph = try WidgetModelGraph.committed()
        #expect(graph.states.map(\.id) == Array(graph.states.indices))
        let plan = ReplayPlan(graph)
        // The model lets midnight pass a second time while yesterday's numbers are an hour old; on a clock the next midnight
        // is a day away. TLC still checks those steps. Any other step the replay can't take is a hole in what it checks.
        let twoMidnights = plan.unreachable.filter { step in
            let from = graph.states[graph.steps[step].from].values
            return graph.steps[step].action == "Midnight" && from.cacheDay == "earlier" && from.cacheAge < 2
        }
        #expect(plan.unreachable == twoMidnights, "No real clock reaches these steps, so the replay can't take them: \(plan.unreachable)")
        #expect(plan.reached == Set(graph.states.indices), "The replay never reaches these states: \(Set(graph.states.indices).subtracting(plan.reached).sorted())")
        var failures: [ReplayFailure] = []
        var taken = 0
        for run in plan.runs {
            let result = try await run.replay(graph)
            failures += result.failures
            taken += result.taken
        }
        // One report for each rule the code breaks, and one if it shows anything else the model doesn't, each with its shortest story.
        for kind in Set(failures.map(\.kind)).sorted() {
            let all = failures.filter { $0.kind == kind }
            Issue.record(Comment(rawValue: all.min { $0.log.count < $1.log.count }!.report(runs: all.count)))
        }
        print("""
            Replayed \(plan.runs.count) of the model's \(graph.steps.count) steps through RhythmKit (\(taken) steps in all), reaching all \
            \(graph.states.count) states; the other \(twoMidnights.count) pass midnight twice in an hour, which no clock does.
            """)
    }
}

/// A state of the model, in its variables (RhythmWidget.tla:10).
struct WidgetModelState: Decodable, Equatable {
    var feedAnswers: Bool
    var cacheDay: String
    var cacheAge: Int
    var drawn: String
    var handAtNow: Bool
    var reloadDue: Bool
    var source: String
    var says: String

    /// The model counts the saved copy's hours even before there is one; with none, there are no hours to compare.
    var comparable: WidgetModelState {
        var state = self
        if cacheDay == "none" { state.cacheAge = 0 }
        return state
    }

    var text: String {
        Mirror(reflecting: self).children.map { "\($0.label!) = \($0.value as? Bool == true ? "TRUE" : $0.value as? Bool == false ? "FALSE" : "\($0.value)")" }
            .joined(separator: ", ")
    }
}

/// TLC's state graph of the model, as `scripts/tlc-graph.swift` writes it.
struct WidgetModelGraph: Decodable {
    struct State: Decodable {
        let id: Int
        let initial: Bool
        let values: WidgetModelState

        enum CodingKeys: CodingKey { case id, initial }

        struct AnyKey: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }

        /// A variable the replay doesn't read would go unchecked, so a state must have exactly the ones it knows.
        init(from decoder: any Decoder) throws {
            let known: Set = ["id", "initial", "feedAnswers", "cacheDay", "cacheAge", "drawn", "handAtNow", "reloadDue", "source", "says"]
            let keys = Set(try decoder.container(keyedBy: AnyKey.self).allKeys.map(\.stringValue))
            guard keys == known else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: """
                    The model's variables are \(keys.subtracting(["id", "initial"]).sorted()) and the replay reads \
                    \(known.subtracting(["id", "initial"]).sorted()). Read each new one in ReplayPhone.observed.
                    """))
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(Int.self, forKey: .id)
            initial = try container.decode(Bool.self, forKey: .initial)
            values = try WidgetModelState(from: decoder)
        }
    }

    struct Step: Decodable {
        let from: Int
        let action: String
        let to: Int
    }

    let states: [State]
    let steps: [Step]

    static func committed() throws -> WidgetModelGraph {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try JSONDecoder().decode(WidgetModelGraph.self, from: Data(contentsOf: root.appending(path: "docs/statechart/RhythmWidget.graph.json")))
    }
}

/// A run for every step of the model: the shortest from a fresh phone that reaches the step's first state at an hour the
/// step can be taken from, then the step. The model keeps no clock, so the plan does: an hour passes within the day only
/// before 11 PM, and midnight passes only from the 11 PM hour.
struct ReplayPlan {
    private struct Node: Hashable {
        let state: Int
        let hour: Int
    }

    private(set) var runs: [ReplayRun] = []
    /// Steps the model allows that no real clock reaches.
    private(set) var unreachable: [Int] = []
    /// The model's states a real clock reaches.
    private(set) var reached: Set<Int> = []

    init(_ graph: WidgetModelGraph) {
        func hour(after action: String, from hour: Int) -> Int? {
            switch action {
            case "NextHour": hour < 23 ? hour + 1 : nil
            case "Midnight": hour == 23 ? 0 : nil
            default: hour
            }
        }
        let outgoing = Dictionary(grouping: graph.steps.indices, by: { graph.steps[$0].from })
        var queue = graph.states.filter(\.initial).flatMap { state in (0..<24).map { Node(state: state.id, hour: $0) } }
        var visited = Set(queue)
        var via: [Node: (from: Node, step: Int)] = [:]
        var next = 0
        while next < queue.count {
            let node = queue[next]
            next += 1
            for step in outgoing[node.state] ?? [] {
                guard let later = hour(after: graph.steps[step].action, from: node.hour) else { continue }
                let target = Node(state: graph.steps[step].to, hour: later)
                if visited.insert(target).inserted {
                    via[target] = (node, step)
                    queue.append(target)
                }
            }
        }
        reached = Set(visited.map(\.state))
        for (index, step) in graph.steps.enumerated() {
            guard var start = queue.first(where: { $0.state == step.from && hour(after: step.action, from: $0.hour) != nil }) else {
                unreachable.append(index)
                continue
            }
            var steps = [index]
            while let back = via[start] {
                steps.insert(back.step, at: 0)
                start = back.from
            }
            runs.append(ReplayRun(state: start.state, hour: start.hour, steps: steps))
        }
    }
}

/// A fresh phone in one of the model's initial states, at five past `hour` on Oct 20, 2026, and the model's steps it takes.
struct ReplayRun {
    let state: Int
    let hour: Int
    /// Indices into the graph's steps, the last one the step this run is for.
    let steps: [Int]

    /// Stops at the first step where the code breaks a rule or shows what the model doesn't: the rest would only repeat it.
    func replay(_ graph: WidgetModelGraph) async throws -> (failures: [ReplayFailure], taken: Int) {
        var phone = try ReplayPhone(hour: hour, onTailnet: graph.states[state].values.feedAnswers)
        defer { try? FileManager.default.removeItem(at: phone.folder) }
        let failures = phone.check(against: graph.states[state].values)
        if !failures.isEmpty { return (failures, 0) }
        for (index, step) in steps.enumerated() {
            try await phone.take(graph.steps[step].action)
            let failures = phone.check(against: graph.states[graph.steps[step].to].values)
            if !failures.isEmpty { return (failures, index + 1) }
        }
        return ([], steps.count)
    }
}

/// The phone as the replay drives it: the clock, the tailnet, the saved copy in a folder of its own, and the timeline iOS
/// shows. Each model step is one call or one tick of the clock (`take`).
struct ReplayPhone {
    static let clock = LocalClock(TimeZone(identifier: "America/Los_Angeles")!)
    /// Nothing listens on port 9, so the request fails at once, as it does off the tailnet.
    static let unreachable = URL(string: "http://127.0.0.1:9/tokenwidget/snapshot.json")!

    let folder = FileManager.default.temporaryDirectory.appending(path: "model-replay-\(UUID().uuidString)")
    let start: (time: Date, onTailnet: Bool)
    var now: Date
    var onTailnet: Bool
    /// The timeline iOS shows: none until its first refresh, while it draws the placeholder (`Provider.placeholder`).
    var timeline: RhythmTimeline?
    /// Where the last refresh's numbers came from.
    var source = "none"
    var log: [(time: Date, action: String)] = []
    var cache: URL { folder.appending(path: "snapshot.json") }

    init(hour: Int, onTailnet: Bool) throws {
        now = Self.clock.time(on: "2026-10-20", hour: hour, minute: 5)
        self.onTailnet = onTailnet
        start = (now, onTailnet)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// The mini's snapshot as published three minutes before `now`: Claude busy every hour up to then.
    static func published(at now: Date) -> WidgetSnapshot {
        let asOf = now.addingTimeInterval(-180)
        let (day, last) = clock.dayAndHour(asOf)
        let hours = (0..<24).map { $0 <= last ? WidgetSnapshot.Hour(claude: 2_000_000, codex: 0) : .quiet }
        return WidgetSnapshot(date: day, timeZone: "America/Los_Angeles", asOf: asOf, days: [WidgetSnapshot.Day(date: day, hours: hours)],
                              typicalDay: Array(repeating: 0, count: 24), fullPetal: 2_000_000, heatCuts: [1, 2, 3, 4, 5], machines: [])
    }

    /// One of the model's steps, as the code takes it.
    mutating func take(_ action: String) async throws {
        switch action {
        case "TimelineFromFeed", "TimelineFromCache", "TimelineNothingSaved":
            // iOS asks for a timeline (`Provider.timeline`, Apps/Widget/RhythmWidget.swift:35-40). Which of the three steps
            // this is, the code decides; the check after it says whether it chose the model's.
            let saved = SnapshotFeed.cached(at: cache)
            var served: WidgetSnapshot?
            var feed = Self.unreachable
            if onTailnet {
                feed = folder.appending(path: "served-\(log.count).json")
                try LedgerJSON.encoder().encode(Self.published(at: now)).write(to: feed)
                served = SnapshotFeed.cached(at: feed)
            }
            let loaded = await RhythmTimeline.load(now: now, from: feed, cache: cache)
            let numbers = loaded.moments.first?.snapshot
            source = numbers == nil ? "none" : numbers == served ? "feed" : numbers == saved ? "cache" : "numbers the phone never had"
            timeline = loaded
        case "NextHour", "Midnight":
            now.addTimeInterval(3600)
        case "LeaveTailnet":
            onTailnet = false
        case "JoinTailnet":
            onTailnet = true
        default:
            throw ReplayError.unknownAction(action)
        }
        log.append((now, action))
    }

    /// What the phone shows, in the model's variables.
    func observed() -> WidgetModelState {
        let saved = SnapshotFeed.cached(at: cache)
        let today = Self.clock.dayAndHour(now).date
        var state = WidgetModelState(
            feedAnswers: onTailnet,
            cacheDay: saved.map { $0.date == today ? "today" : $0.date < today ? "earlier" : "a later day" } ?? "none",
            // The hour marks the saved numbers have aged past, two meaning two or more. Los Angeles is a whole number of
            // hours from UTC, so its hour marks are UTC's.
            cacheAge: saved.map { min(2, Int(now.timeIntervalSince1970 / 3600) - Int($0.asOf.timeIntervalSince1970 / 3600)) } ?? 0,
            drawn: "placeholder", handAtNow: false, reloadDue: true, source: source, says: "nothing")
        guard let timeline else { return state }
        state.reloadDue = now >= timeline.reload
        // iOS shows the timeline's last moment that has come, judged at its own date (`Entry.now`, RhythmWidget.swift:38).
        guard let moment = timeline.moments.last(where: { $0.date <= now }) else {
            state.drawn = "no moment yet"
            return state
        }
        guard let snapshot = moment.snapshot else {
            // RhythmEntryView draws RhythmWaiting for a moment with no numbers (RhythmWidget.swift:68-74).
            state.drawn = "waiting"
            state.says = "waiting"
            return state
        }
        state.drawn = snapshot == .sample ? "sample" : snapshot == saved ? "snapshot" : "numbers the phone never had"
        // The views draw `shown(at:)` and put the dot at its hour (RhythmViews.swift:29, Bloom.swift:44), so the dot sits at
        // the moment shown when the numbers drawn reach it.
        state.handAtNow = snapshot.shown(at: moment.date).asOf >= moment.date
        state.says = switch snapshot.status(installExpires: nil, now: moment.date) {
        case nil: "nothing"
        case .old?: "as of"
        case .otherDay?: "yesterday"
        case .reinstall?, .silent?: "a reinstall or silent-Mac line"
        }
        return state
    }

    /// Juan's rules on what the phone shows, and whether it's the state the model says.
    func check(against model: WidgetModelState) -> [ReplayFailure] {
        let seen = observed()
        var kinds = WidgetRule.allCases.filter { !$0.holds(seen) }.map(\.rawValue)
        if seen.comparable != model.comparable { kinds.append("differs from the model") }
        return kinds.map { ReplayFailure(kind: $0, start: start, log: log, seen: seen, model: model) }
    }
}

enum ReplayError: Error, CustomStringConvertible {
    case unknownAction(String)

    var description: String {
        switch self {
        case .unknownAction(let action): "The model has a step the replay can't take, \(action): add it to ReplayPhone.take."
        }
    }
}

/// Juan's three rules (Oct 30), as RhythmWidget.tla states them.
enum WidgetRule: String, CaseIterable {
    case noInventedWeek = "NoInventedWeek"
    case noOtherDayAsToday = "NoOtherDayAsToday"
    case noFakeQuietHours = "NoFakeQuietHours"

    var sentence: String {
        switch self {
        case .noInventedWeek: "The widget never draws the invented sample week as your numbers."
        case .noOtherDayAsToday: "The widget never shows another day's numbers as today's."
        case .noFakeQuietHours: "Hours after the widget's last numbers never look quiet."
        }
    }

    func holds(_ state: WidgetModelState) -> Bool {
        switch self {
        case .noInventedWeek: state.drawn != "sample"
        case .noOtherDayAsToday: !(state.drawn == "snapshot" && state.handAtNow) || state.cacheDay == "today"
        case .noFakeQuietHours: !(state.drawn == "snapshot" && state.handAtNow && state.cacheDay == "today") || state.cacheAge < 2
        }
    }
}

/// Where a run stopped: a rule the code broke there, or a state other than the model's.
struct ReplayFailure {
    /// The rule's name, or "differs from the model".
    let kind: String
    let start: (time: Date, onTailnet: Bool)
    let log: [(time: Date, action: String)]
    let seen: WidgetModelState
    let model: WidgetModelState

    static let words = [
        "TimelineFromFeed": "iOS asks for a timeline and the mini answers",
        "TimelineFromCache": "iOS asks for a timeline, the mini doesn't answer, and the saved copy is drawn",
        "TimelineNothingSaved": "iOS asks for a timeline, the mini doesn't answer, and nothing is saved",
        "NextHour": "an hour passes",
        "Midnight": "an hour passes, across midnight",
        "LeaveTailnet": "the phone leaves the tailnet",
        "JoinTailnet": "the phone joins the tailnet",
    ]

    /// The shortest story of it, as the steps the model took with the clock's time after each.
    func report(runs: Int) -> String {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().hour().minute().locale(Locale(identifier: "en_US"))
        style.timeZone = ReplayPhone.clock.timeZone
        let headline = WidgetRule(rawValue: kind).map { "\($0.rawValue): \"\($0.sentence)\" The code breaks it in \(runs) runs. The shortest:" }
            ?? "The code shows something the model doesn't in \(runs) runs. The shortest:"
        return ([headline, "  \(start.time.formatted(style))  a fresh install, \(start.onTailnet ? "on" : "off") the tailnet"]
            + log.map { "  \($0.time.formatted(style))  \(Self.words[$0.action] ?? $0.action) (\($0.action))" }
            + ["Then the code shows:  \(seen.text)", "and the model says:   \(model.text)"]).joined(separator: "\n")
    }
}
