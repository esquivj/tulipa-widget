import Foundation
import Testing
@testable import TokenLedger

@Test(arguments: 0..<1000)
func `every millisecond survives a read and a write`(millis: Int) throws {
    let text = "2026-05-23T13:32:18.\(String(String(millis + 1000).dropFirst()))Z"
    let date = try #require(Timestamp.parse(text))
    #expect(Timestamp.format(date) == text)
}
