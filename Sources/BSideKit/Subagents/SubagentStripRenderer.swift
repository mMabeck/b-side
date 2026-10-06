import Foundation

public enum SubagentStripRenderer {
    public static let cardBodyRowCount = 4
    public static let cardRowCount = cardBodyRowCount + 2
    public static let labelRowCount = 1
    public static let totalRowCount = cardRowCount + labelRowCount

    public static let minCardWidth = 30
    private static let columnGap = 1

    public struct CardSlot: Equatable {
        public let childId: String
        public let columnRange: Range<Int>
        public init(childId: String, columnRange: Range<Int>) {
            self.childId = childId
            self.columnRange = columnRange
        }
    }

    public struct Result: Equatable {
        public let lines: [String]
        public let slots: [CardSlot]
        public let mainHintRange: Range<Int>?

        public init(lines: [String], slots: [CardSlot], mainHintRange: Range<Int>?) {
            self.lines = lines
            self.slots = slots
            self.mainHintRange = mainHintRange
        }
    }

    private static let spinnerFrames: [Character] = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]
    /// Pi's own spinner rate.
    public static let spinnerFrameInterval: TimeInterval = 0.08

    // Terminal palette codes, not RGB, so colours follow the Ghostty theme.
    private enum SGR {
        static let reset = "\u{1B}[0m"
        static let dim = "\u{1B}[2m"
        static let bold = "\u{1B}[1m"
        static let magenta = "\u{1B}[35m"
        static let yellow = "\u{1B}[33m"
        static let red = "\u{1B}[31m"
        static let brightBlack = "\u{1B}[90m"
    }

    public static func render(runs: [ChildRun], viewedChildId: String?, columns: Int, now: Date) -> Result {
        guard !runs.isEmpty, columns > 0 else {
            return Result(lines: [], slots: [], mainHintRange: nil)
        }

        guard columns >= minCardWidth else {
            let (labelLine, mainHintRange) = renderLabelRow(runs: runs, columns: columns, hiddenCount: 0)
            let blankRow = String(repeating: " ", count: columns)
            return Result(
                lines: Array(repeating: blankRow, count: cardRowCount) + [labelLine],
                slots: [],
                mainHintRange: mainHintRange
            )
        }

        let maxCards = max(1, (columns + columnGap) / (minCardWidth + columnGap))
        let shown = Array(runs.prefix(maxCards))
        let hiddenCount = runs.count - shown.count

        let totalGaps = columnGap * (shown.count - 1)
        let cardWidth = max(minCardWidth, (columns - totalGaps) / max(shown.count, 1))

        var cardLines: [[String]] = []
        var slots: [CardSlot] = []
        var cursor = 0
        for run in shown {
            let isViewed = run.id == viewedChildId
            cardLines.append(renderCard(run, width: cardWidth, isViewed: isViewed, now: now))
            slots.append(CardSlot(childId: run.id, columnRange: cursor..<(cursor + cardWidth)))
            cursor += cardWidth + columnGap
        }

        var rows: [String] = []
        for rowIndex in 0..<cardRowCount {
            var row = ""
            for (index, lines) in cardLines.enumerated() {
                if index > 0 { row += String(repeating: " ", count: columnGap) }
                row += lines[rowIndex]
            }
            rows.append(row)
        }

        let (labelLine, mainHintRange) = renderLabelRow(runs: runs, columns: columns, hiddenCount: hiddenCount)
        rows.append(labelLine)

        return Result(lines: rows, slots: slots, mainHintRange: mainHintRange)
    }

    private static func renderCard(_ run: ChildRun, width: Int, isViewed: Bool, now: Date) -> [String] {
        let isFinished = run.state == .completed || run.state == .failed
        let color: String
        switch run.state {
        case .active: color = SGR.magenta
        case .blocked: color = SGR.yellow
        case .failed: color = SGR.red
        case .completed: color = SGR.brightBlack
        }
        let bodyColor = isFinished ? SGR.brightBlack : ""

        let inner = width - 2
        let title = run.taskLabel.isEmpty ? run.agent : "\(run.agent) · \(run.taskLabel)"
        let room = max(0, inner - 3)
        let clippedTitle = clip(title, width: room)

        let topLeft = isViewed ? "╔═ " : "┌─ "
        let topRight = isViewed ? "╗" : "┐"
        let botLeft = isViewed ? "╚" : "└"
        let botRight = isViewed ? "╝" : "┘"
        let horizontal = isViewed ? "═" : "─"
        let vertical = isViewed ? "║" : "│"

        let fillCount = max(0, inner - 3 - cellWidth(of: clippedTitle))
        let titleStyle = isViewed ? SGR.bold + color : color
        var lines: [String] = []
        lines.append(
            titleStyle + topLeft + SGR.reset + titleStyle + clippedTitle + SGR.reset
                + color + " " + String(repeating: horizontal, count: fillCount) + topRight + SGR.reset
        )

        func bodyRow(_ text: String, textColor: String) -> String {
            let visible = fit(text, width: inner - 2)
            return color + vertical + SGR.reset + " " + textColor + visible + SGR.reset + " " + color + vertical + SGR.reset
        }

        var toolRows = run.toolLines.suffix(cardBodyRowCount - 1).map { line in bodyRow("→ \(line)", textColor: bodyColor) }
        while toolRows.count < cardBodyRowCount - 1 {
            toolRows.append(bodyRow("", textColor: bodyColor))
        }
        lines.append(contentsOf: toolRows)

        let elapsed = (run.endedAt ?? now).timeIntervalSince(run.startedAt)
        let statusText: String
        let statusColor: String
        switch run.state {
        case .active:
            let frame = spinnerFrames[max(0, Int(elapsed / spinnerFrameInterval)) % spinnerFrames.count]
            statusText = "\(frame) working  \(formatElapsed(elapsed))"
            statusColor = color
        case .blocked:
            statusText = "! waiting for you  \(formatElapsed(elapsed))"
            statusColor = color
        case .completed:
            statusText = "✔ done  \(formatElapsed(elapsed))"
            statusColor = bodyColor
        case .failed:
            statusText = "✗ failed  \(formatElapsed(elapsed))"
            statusColor = color
        }
        lines.append(bodyRow(statusText, textColor: statusColor))

        lines.append(color + botLeft + String(repeating: horizontal, count: inner) + botRight + SGR.reset)
        return lines
    }

    private static func renderLabelRow(runs: [ChildRun], columns: Int, hiddenCount: Int) -> (String, Range<Int>?) {
        let running = runs.filter { $0.state == .active }.count
        let blocked = runs.filter { $0.state == .blocked }.count
        let done = runs.filter { $0.state == .completed || $0.state == .failed }.count

        var parts: [String] = ["subagents"]
        if running > 0 { parts.append("\(running) running") }
        if blocked > 0 { parts.append("\(blocked) blocked") }
        if done > 0 { parts.append("\(done) done") }
        if hiddenCount > 0 { parts.append("+\(hiddenCount) more") }
        let label = " " + parts.joined(separator: " · ") + " "

        let hint = "click a card to view · ⌃⌘0 main"
        // Clamped: a long label can exceed a narrow strip, so `hintStart` must not land past the line's end.
        let hintStart = min(max(label.count, columns - hint.count - 1), columns)
        let ruleWidth = max(0, hintStart - label.count)
        let plain = label + String(repeating: "─", count: ruleWidth) + " " + hint
        let padded = fit(plain, width: columns)

        let hintLowerBound = min(hintStart + 1, columns)
        let hintUpperBound = min(columns, hintStart + 1 + hint.count)
        let hintRange = hintLowerBound..<max(hintLowerBound, hintUpperBound)
        return (SGR.dim + padded + SGR.reset, hintRange.isEmpty ? nil : hintRange)
    }

    static func formatElapsed(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        if total < 60 {
            return "\(total)s"
        }
        let minutes = total / 60
        let seconds = total % 60
        return "\(minutes)m \(String(format: "%02d", seconds))s"
    }

    static func fit(_ text: String, width: Int) -> String {
        let clipped = clip(text, width: width)
        return clipped + String(repeating: " ", count: max(0, width - cellWidth(of: clipped)))
    }

    /// Flattens newlines, tabs and other control characters to single spaces so a tool line
    /// (e.g. a heredoc command) stays on one row, then clips to `width` terminal cells.
    static func clip(_ text: String, width: Int) -> String {
        var result = ""
        var used = 0
        var lastWasSpace = false
        for character in text {
            let isBreak = character.isWhitespace || character.unicodeScalars.contains { $0.properties.generalCategory == .control }
            if isBreak {
                if lastWasSpace || result.isEmpty { continue }
                lastWasSpace = true
            } else {
                lastWasSpace = false
            }
            let piece: Character = isBreak ? " " : character
            let pieceWidth = cellWidth(of: piece)
            guard used + pieceWidth <= width else { break }
            result.append(piece)
            used += pieceWidth
        }
        return result
    }

    static func cellWidth(of text: String) -> Int {
        text.reduce(0) { $0 + cellWidth(of: $1) }
    }

    private static func cellWidth(of character: Character) -> Int {
        guard let scalar = character.unicodeScalars.first else { return 0 }
        if character.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) { return 2 }
        if character.unicodeScalars.contains("\u{FE0F}") && scalar.properties.isEmoji { return 2 }
        return isEastAsianWide(scalar.value) ? 2 : 1
    }

    private static func isEastAsianWide(_ value: UInt32) -> Bool {
        switch value {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0x33FF, 0x3400...0x4DBF, 0x4E00...0x9FFF,
             0xA000...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF, 0xFE30...0xFE4F, 0xFF00...0xFF60,
             0xFFE0...0xFFE6, 0x20000...0x3FFFD:
            return true
        default:
            return false
        }
    }
}
