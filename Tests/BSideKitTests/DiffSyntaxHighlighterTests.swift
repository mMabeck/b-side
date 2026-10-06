import AppKit
import Testing

@testable import BSideKit

struct DiffSyntaxHighlighterTests {
    @Test("Color runs are applied onto the target row ranges in the diff's rendered attributed string")
    func applyColorRunsMapsOntoRowRanges() {
        // Two "rows" of rendered diff text, back to back: "foo" then "bar".
        let result = NSMutableAttributedString(string: "foobar")
        let rowRanges = [NSRange(location: 0, length: 3), NSRange(location: 3, length: 3)]
        let rowTextLengths = [3, 3]
        let runsByLine: [[DiffSyntaxHighlighter.LineColorRun]] = [
            [.init(range: NSRange(location: 0, length: 3), color: .systemGreen)],
        ]

        // Side text only reconstructed row 1 ("bar"), so it's the only entry in `rowIndices`.
        DiffSyntaxHighlighter.applyColorRuns(
            runsByLine, toRowIndices: [1], rowTextLengths: rowTextLengths, rowRanges: rowRanges, in: result
        )

        #expect(result.attribute(.foregroundColor, at: 3, effectiveRange: nil) as? NSColor == .systemGreen)
        #expect(result.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
    }

    @Test("A run that would overflow its row's own text length is skipped, not misapplied onto the next row")
    func overflowingRunIsSkipped() {
        let result = NSMutableAttributedString(string: "foobar")
        let rowRanges = [NSRange(location: 0, length: 3), NSRange(location: 3, length: 3)]
        // Row 0's reconstructed text was somehow shorter than the highlighted line claims.
        let rowTextLengths = [2, 3]
        let runsByLine: [[DiffSyntaxHighlighter.LineColorRun]] = [
            [.init(range: NSRange(location: 0, length: 3), color: .systemRed)],
        ]

        DiffSyntaxHighlighter.applyColorRuns(
            runsByLine, toRowIndices: [0], rowTextLengths: rowTextLengths, rowRanges: rowRanges, in: result
        )

        #expect(result.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
        #expect(result.attribute(.foregroundColor, at: 3, effectiveRange: nil) == nil)
    }

    @Test("Keywords and strings are coloured, and leading indentation keeps its offsets")
    func swiftSnippetKeepsIndentation() async throws {
        let code = "\n    let x = \"a\" // c"
        let runs = try #require(await SyntaxHighlighter.shared.colorRuns(for: code, language: "swift", isDark: false))

        #expect(runs.count == 2)
        let line = runs[1]
        func color(at offset: Int) -> NSColor? { line.first { NSLocationInRange(offset, $0.range) }?.color }
        #expect(color(at: 4) != color(at: 0))
        #expect(color(at: 4) == color(at: 6))
        #expect(color(at: 12) != color(at: 4))
        #expect(color(at: 12) == color(at: 14))
        #expect(color(at: 0) == color(at: 3))
    }
}
