import Foundation

struct SplitDiffRow: Equatable {
    struct Cell: Equatable {
        let number: Int
        let text: String
        let isChanged: Bool
    }

    struct Fold: Equatable {
        let hiddenLines: Int?
        let context: String

        var label: String {
            var parts = ["⋯"]
            if let hiddenLines { parts.append("\(hiddenLines) unchanged line\(hiddenLines == 1 ? "" : "s")") }
            if !context.isEmpty { parts.append("· \(context)") }
            return parts.joined(separator: " ")
        }
    }

    var left: Cell?
    var right: Cell?
    var fold: Fold?
}

struct SplitDiffLayout: Equatable {
    var rows: [SplitDiffRow] = []
    var rowForUnified: [Int] = []

    /// A block's removed rows and added rows share split rows, so the span is the min/max over all of them.
    func rowRange(of block: DiffChangeBlock) -> ClosedRange<Int>? {
        guard block.lastRow < rowForUnified.count, block.firstRow <= block.lastRow else { return nil }
        let mapped = rowForUnified[block.firstRow...block.lastRow]
        guard let first = mapped.min(), let last = mapped.max() else { return nil }
        return first...last
    }
}

enum SplitDiffPairing {
    static func layout(for rows: [UnifiedDiffRenderer.Row]) -> SplitDiffLayout {
        var result = SplitDiffLayout()
        result.rowForUnified = Array(repeating: 0, count: rows.count)
        var lastOld = 0
        var lastNew = 0
        var index = 0

        while index < rows.count {
            let row = rows[index]
            switch row.kind {
            case .separator:
                let next = rows[(index + 1)...].first { $0.kind != .separator }
                var hidden: Int?
                if let next {
                    if let new = next.newLineNumber { hidden = new - lastNew - 1 } else if let old = next.oldLineNumber { hidden = old - lastOld - 1 }
                }
                let context = row.text.drop(while: { $0 == "⋯" || $0 == " " })
                result.rowForUnified[index] = result.rows.count
                result.rows.append(SplitDiffRow(fold: .init(hiddenLines: hidden.flatMap { $0 > 0 ? $0 : nil }, context: String(context))))
                index += 1
            case .context:
                result.rowForUnified[index] = result.rows.count
                result.rows.append(SplitDiffRow(
                    left: .init(number: row.oldLineNumber ?? 0, text: row.text, isChanged: false),
                    right: .init(number: row.newLineNumber ?? 0, text: row.text, isChanged: false)
                ))
                lastOld = row.oldLineNumber ?? lastOld
                lastNew = row.newLineNumber ?? lastNew
                index += 1
            case .removed, .added:
                let removedStart = index
                while index < rows.count, rows[index].kind == .removed { index += 1 }
                let addedStart = index
                while index < rows.count, rows[index].kind == .added { index += 1 }
                let removedCount = addedStart - removedStart
                let addedCount = index - addedStart
                let base = result.rows.count
                for offset in 0..<max(removedCount, addedCount) {
                    var split = SplitDiffRow()
                    if offset < removedCount {
                        let removed = rows[removedStart + offset]
                        split.left = .init(number: removed.oldLineNumber ?? 0, text: removed.text, isChanged: true)
                        result.rowForUnified[removedStart + offset] = base + offset
                        lastOld = removed.oldLineNumber ?? lastOld
                    }
                    if offset < addedCount {
                        let added = rows[addedStart + offset]
                        split.right = .init(number: added.newLineNumber ?? 0, text: added.text, isChanged: true)
                        result.rowForUnified[addedStart + offset] = base + offset
                        lastNew = added.newLineNumber ?? lastNew
                    }
                    result.rows.append(split)
                }
            }
        }
        return result
    }
}
