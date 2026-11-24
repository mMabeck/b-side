import AppKit

enum DiffSyntaxHighlighter {
    static let maxHighlightableRowCount = 5000

    struct LineColorRun: Equatable {
        let range: NSRange
        let color: NSColor
        var fontStyle: SyntaxFontStyle = []
    }

    static func applyColorRuns(
        _ colorRunsByLine: [[Self.LineColorRun]],
        toRowIndices rowIndices: [Int],
        rowTextLengths: [Int],
        rowRanges: [NSRange],
        in result: NSMutableAttributedString,
        bodyFont: NSFont? = nil
    ) {
        var variants: [SyntaxFontStyle: NSFont] = [:]
        func font(for style: SyntaxFontStyle) -> NSFont? {
            guard let bodyFont, !style.isEmpty else { return nil }
            if let cached = variants[style] { return cached }
            var font = bodyFont
            for (flag, trait) in [(SyntaxFontStyle.italic, NSFontTraitMask.italicFontMask), (.bold, .boldFontMask)]
            where style.contains(flag) {
                font = NSFontManager.shared.convert(font, toHaveTrait: trait)
            }
            variants[style] = font
            return font
        }
        for (lineIndex, rowIndex) in rowIndices.enumerated() {
            guard lineIndex < colorRunsByLine.count,
                  rowIndex < rowRanges.count, rowIndex < rowTextLengths.count else { continue }
            let runs = colorRunsByLine[lineIndex]
            guard !runs.isEmpty else { continue }
            let rowRange = rowRanges[rowIndex]
            let rowTextLength = rowTextLengths[rowIndex]
            for run in runs {
                guard NSMaxRange(run.range) <= rowTextLength else { continue }
                let target = NSRange(location: rowRange.location + run.range.location, length: run.range.length)
                guard target.location + target.length <= result.length else { continue }
                result.addAttribute(.foregroundColor, value: run.color, range: target)
                if let styled = font(for: run.fontStyle) { result.addAttribute(.font, value: styled, range: target) }
            }
        }
    }
}
