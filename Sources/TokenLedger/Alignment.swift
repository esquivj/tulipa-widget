import Foundation

/// Compares two activity series against each other at a range of offsets. If the ledger's times are right, its activity
/// lines up with an outside record of the same work (git commits) at an offset near zero.
public enum Alignment {
    /// Pearson correlation of `a` shifted by `lag` against `b`, over the positions both cover.
    public static func correlation(_ a: [Double], _ b: [Double], lag: Int, circular: Bool = false) -> Double {
        var x: [Double] = []
        var y: [Double] = []
        for index in b.indices {
            var shifted = index + lag
            if circular { shifted = ((shifted % a.count) + a.count) % a.count }
            guard a.indices.contains(shifted) else { continue }
            x.append(a[shifted])
            y.append(b[index])
        }
        guard x.count > 2 else { return 0 }
        let mx = x.reduce(0, +) / Double(x.count)
        let my = y.reduce(0, +) / Double(y.count)
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for (u, v) in zip(x, y) {
            sxy += (u - mx) * (v - my)
            sxx += (u - mx) * (u - mx)
            syy += (v - my) * (v - my)
        }
        return sxx > 0 && syy > 0 ? sxy / (sxx * syy).squareRoot() : 0
    }

    /// The lag in `lags` where `a` best matches `b`, with every lag's score.
    public static func bestLag(_ a: [Double], _ b: [Double], lags: some Sequence<Int>, circular: Bool = false) -> (lag: Int, scores: [Int: Double]) {
        let scores = Dictionary(uniqueKeysWithValues: lags.map { ($0, correlation(a, b, lag: $0, circular: circular)) })
        let best = scores.max { ($0.value, -abs($0.key)) < ($1.value, -abs($1.key)) }!
        return (best.key, scores)
    }
}
