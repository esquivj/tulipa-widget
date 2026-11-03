import Foundation
import Testing
import TokenLedger
@testable import RhythmKit

struct InstallExpiryTests {
    let pacific = TimeZone(identifier: "America/Los_Angeles")!

    @Test func `the expiry is read from inside a profile's signed envelope`() {
        let profile = Data("\u{30}\u{82}binary-prefix<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict><key>Name</key><string>iOS Team Provisioning Profile</string><key>ExpirationDate</key><date>2026-11-06T21:28:00Z</date></dict></plist>binary-suffix".utf8)
        #expect(InstallExpiry.parse(profile) == Timestamp.parse("2026-11-06T21:28:00Z"))
        #expect(InstallExpiry.parse(Data("no plist here".utf8)) == nil)
    }

    @Test func `the reinstall date appears only in the last two days, dated locally`() {
        let expires = Timestamp.parse("2026-11-07T05:00:00Z")!
        #expect(InstallExpiry.due(expires: expires, asOf: Timestamp.parse("2026-11-04T04:00:00Z")!, timeZone: pacific) == nil)
        #expect(InstallExpiry.due(expires: expires, asOf: Timestamp.parse("2026-11-05T06:00:00Z")!, timeZone: pacific) == "Nov 6")
        #expect(InstallExpiry.due(expires: nil, asOf: .now, timeZone: pacific) == nil)
    }
}
