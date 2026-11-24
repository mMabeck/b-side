import Testing

@testable import BSideKit

@Suite struct SplitDiffPairingTests {
    @Test("pairs removed and added lines, pads the shorter side and sizes folded context")
    func pairsAndFolds() {
        let diff = """
        @@ -1,3 +1,4 @@
         keep
        -old one
        -old two
        +new one
        +new two
        +new three
        @@ -20,2 +21,2 @@ func tail()
         tail
        -gone
        +here
        """
        let rows = UnifiedDiffRenderer.parse(diff)
        let layout = SplitDiffPairing.layout(for: rows)

        #expect(layout.rows.count == 7)
        #expect(layout.rows[1].left?.text == "old one" && layout.rows[1].right?.text == "new one")
        #expect(layout.rows[3].left == nil && layout.rows[3].right?.text == "new three")
        #expect(layout.rows[4].fold == SplitDiffRow.Fold(hiddenLines: 16, context: "func tail()"))
        #expect(layout.rowRange(of: DiffChangeBlock(firstRow: 1, lastRow: 5)) == 1...3)
    }
}
