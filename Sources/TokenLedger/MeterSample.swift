import Foundation

/// One reading of an account-wide plan window, read from the tool itself (`Limits`). The vendor's server counts every
/// Mac, the web and the phone, so a reading is never added to another: the newest one wins.
public struct MeterSample: Codable, Hashable, Sendable {
    public var vendor: Vendor
    /// "session" for a 5-hour window, "weekly" for a 7-day one.
    public var window: String
    public var windowMinutes: Int
    public var usedPercent: Double
    public var resetsAt: Date?
    public var time: Date

    public init(vendor: Vendor, window: String, windowMinutes: Int, usedPercent: Double, resetsAt: Date?, time: Date) {
        self.vendor = vendor
        self.window = window
        self.windowMinutes = windowMinutes
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.time = time
    }

    /// "session" for a window up to 5 hours, "weekly" for one of 7 days or more, else its length in minutes.
    public static func windowName(minutes: Int) -> String {
        minutes <= 300 ? "session" : minutes >= 10_080 ? "weekly" : "\(minutes)m"
    }

    /// Percent left at `date`. A window that has reset since the reading is whole again.
    public func percentLeft(at date: Date) -> Double {
        if let resetsAt, resetsAt <= date { return 100 }
        return max(0, min(100, 100 - usedPercent))
    }
}
