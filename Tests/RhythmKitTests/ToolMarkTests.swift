import Foundation
import SwiftUI
import Testing
@testable import RhythmKit

struct ToolMarkTests {
    /// The brands' own files, in docs/marks.
    static let marks = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "docs/marks")

    func svg(_ file: String) throws -> String { try String(contentsOf: Self.marks.appending(path: file), encoding: .utf8) }

    func paths(_ svg: String) -> [String] { svg.matches(of: #/ d="([^"]*)"/#).map { String($0.1) } }

    /// The one fill a file's paths use, as RGB: "#0A0A0A", "black" or "white".
    func fill(_ svg: String) -> UInt32? {
        let fills = Set(svg.matches(of: #/<path[^>]* fill="([^"]*)"/#).map { String($0.1) })
        guard fills.count == 1, let fill = fills.first else { return nil }
        return switch fill {
        case "black": 0x000000
        case "white": 0xFFFFFF
        default: UInt32(fill.dropFirst(), radix: 16)
        }
    }

    @Test(arguments: [
        (PetalTool.claude, "Claude Spark - Clay.svg", "Claude Spark - Clay.svg"),
        (.codex, "OAI_OpenAI-Blossom_Black.svg", "OAI_OpenAI-Blossom_White.svg"),
        (.grok, "Grok_Logomark_Dark.svg", "Grok_Logomark_Light.svg"),
    ])
    func `each mark is its brand's file, unchanged, in that file's colors`(tool: PetalTool, onLight: String, onDark: String) throws {
        let light = try svg(onLight), dark = try svg(onDark)
        #expect(MarkOutline.data[tool] == paths(light))
        #expect(MarkOutline.data[tool] == paths(dark))
        #expect(RhythmPalette.markHex[tool]?.light == fill(light))
        #expect(RhythmPalette.markHex[tool]?.dark == fill(dark))
    }

    @Test func `a mark fills its frame by its own outline, not its file's canvas`() {
        for tool in PetalTool.allCases {
            let drawn = MarkShape(tool: tool).path(in: CGRect(x: 0, y: 0, width: 10, height: 10)).cgPath.boundingBoxOfPath
            #expect(abs(max(drawn.width, drawn.height) - 10) < 0.01)
            #expect(abs(drawn.midX - 5) < 0.01 && abs(drawn.midY - 5) < 0.01)
        }
        // OpenAI's file keeps its clear space around the Blossom: 183 to 533 of 716.
        let blossom = MarkOutline.outline(.codex).bounds
        #expect(blossom.minX > 180 && blossom.maxX < 536)
    }

    @Test func `tinted and Lock Screen looks draw every mark in the one ink`() {
        let palette = RhythmLook.vibrant.palette
        #expect(PetalTool.allCases.allSatisfy { palette.mark($0) == palette.primary })
    }
}
