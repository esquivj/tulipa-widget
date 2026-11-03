import Foundation

/// Token counts as the widget writes them: 950, 61K, 2.3M, 303M, 1.1B, 11B. One decimal below ten of a unit, whole
/// numbers from there, and a count that rounds up to the next unit moves to it, so never "1000K".
public enum TokenCount {
    public static func short(_ tokens: Int) -> String {
        guard tokens >= 1_000 else { return "\(max(0, tokens))" }
        let units: [(size: Double, name: String)] = [(1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")]
        var index = units.firstIndex { Double(tokens) >= $0.size } ?? units.count - 1
        if index > 0, (Double(tokens) / units[index].size).rounded() >= 1_000 { index -= 1 }
        let value = Double(tokens) / units[index].size
        let tenths = (value * 10).rounded() / 10
        return (tenths < 10 ? String(format: "%.1f", tenths) : "\(Int(value.rounded()))") + units[index].name
    }
}
