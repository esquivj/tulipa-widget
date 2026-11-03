// Turns TLC's dump of a spec's state graph (`-dump dot,actionlabels`) into the JSON RhythmModelReplayTests replays:
// every state the model can reach with its variables, and every step as from, action and to. TLC names states by
// fingerprints that change from run to run, so states are numbered breadth-first from the initial ones instead, and
// the same model always gives the same file.
//
//   swift scripts/tlc-graph.swift docs/statechart/RhythmWidget.tla .build/verify/RhythmWidget.dot > graph.json
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("tlc-graph: \(message)\n".utf8))
    exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else { fail("usage: swift scripts/tlc-graph.swift SPEC.tla DUMP.dot") }
guard let spec = try? String(contentsOfFile: arguments[1], encoding: .utf8) else { fail("can't read \(arguments[1])") }
guard let dump = try? String(contentsOfFile: arguments[2], encoding: .utf8) else { fail("can't read \(arguments[2])") }

// The spec's variables, in the order it declares them, so each state reads the way the spec does.
guard let declaration = spec.split(separator: "\n").first(where: { $0.hasPrefix("VARIABLES ") || $0.hasPrefix("VARIABLE ") }) else {
    fail("\(arguments[1]) declares its variables on no single VARIABLES line")
}
let variables = declaration.split(separator: " ", maxSplits: 1)[1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }

struct State {
    var initial: Bool
    var values: [String: String]
}

/// A TLA+ value as JSON. The model only holds strings, naturals and booleans.
func json(_ value: String) -> String {
    switch value {
    case "TRUE": return "true"
    case "FALSE": return "false"
    case _ where Int(value) != nil: return value
    case _ where value.count >= 2 && value.hasPrefix("\"") && value.hasSuffix("\"") && !value.dropFirst().dropLast().contains(where: { $0 == "\"" || $0 == "\\" }):
        return value
    default: fail("\(value) isn't a string, number or boolean, which is all the replay reads")
    }
}

var states: [String: State] = [:]
var steps: [(from: String, action: String, to: String)] = []
for line in dump.split(separator: "\n").map(String.init) {
    guard let label = line.range(of: " [label=\"") else { continue }
    let head = line[..<label.lowerBound]
    let rest = line[label.upperBound...]
    if let arrow = head.range(of: " -> ") {
        // `from -> to [label="Action",...]`
        guard let close = rest.firstIndex(of: "\"") else { fail("no action on \(line)") }
        steps.append((String(head[..<arrow.lowerBound]), String(rest[..<close]), String(head[arrow.upperBound...])))
        continue
    }
    // `fingerprint [label="/\\ name = value\n/\\ ...",style = filled]`: the initial states are the filled ones. The label's own
    // quotes are escaped, so it ends at the line's last quote.
    let fingerprint = String(head)
    guard Int64(fingerprint) != nil, let close = rest.lastIndex(of: "\"") else { continue }
    var values: [String: String] = [:]
    for part in rest[..<close].components(separatedBy: "\\n") {
        guard part.hasPrefix("/\\\\ "), let equals = part.range(of: " = ") else { fail("can't read \(part) in \(line)") }
        let name = String(part[part.index(part.startIndex, offsetBy: 4)..<equals.lowerBound])
        values[name] = json(part[equals.upperBound...].replacingOccurrences(of: "\\\"", with: "\""))
    }
    guard Set(values.keys) == Set(variables) else { fail("a state has \(values.keys.sorted()), the spec declares \(variables)") }
    states[fingerprint] = State(initial: rest[close...].contains("style = filled"), values: values)
}
guard !states.isEmpty else { fail("\(arguments[2]) holds no states") }

func text(_ state: State) -> String {
    variables.map { "\"\($0)\": \(state.values[$0]!)" }.joined(separator: ", ")
}

// Breadth-first from the initial states, each state's steps in order of action and then target.
let outgoing = Dictionary(grouping: steps, by: \.from)
var order = states.filter(\.value.initial).map(\.key).sorted { text(states[$0]!) < text(states[$1]!) }
var number = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
var next = 0
while next < order.count {
    let from = order[next]
    next += 1
    for step in (outgoing[from] ?? []).sorted(by: { ($0.action, text(states[$0.to]!)) < ($1.action, text(states[$1.to]!)) }) where number[step.to] == nil {
        guard states[step.to] != nil else { fail("a step goes to \(step.to), which the dump never lists") }
        number[step.to] = order.count
        order.append(step.to)
    }
}
guard order.count == states.count else { fail("\(states.count - order.count) states aren't reachable from an initial one") }

let stateLines = order.enumerated().map { id, fingerprint in
    "    {\"id\": \(id), \"initial\": \(states[fingerprint]!.initial), \(text(states[fingerprint]!))}"
}
let stepLines = Set(steps.map { "\(number[$0.from]!) \($0.action) \(number[$0.to]!)" }).map { $0.split(separator: " ") }
    .sorted { (Int($0[0])!, $0[1], Int($0[2])!) < (Int($1[0])!, $1[1], Int($1[2])!) }
    .map { "    {\"from\": \($0[0]), \"action\": \"\($0[1])\", \"to\": \($0[2])}" }
print("""
{
  "about": "TLC's state graph of \(URL(filePath: arguments[1]).lastPathComponent), written by scripts/verify-widget.sh: \
every state the model can reach and every step between them. RhythmModelReplayTests replays each step through RhythmKit.",
  "states": [
\(stateLines.joined(separator: ",\n"))
  ],
  "steps": [
\(stepLines.joined(separator: ",\n"))
  ]
}
""")
