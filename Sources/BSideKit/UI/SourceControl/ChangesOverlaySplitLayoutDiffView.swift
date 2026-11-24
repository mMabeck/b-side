import AppKit
import SwiftUI

enum SplitRowStyle: UInt8 {
    case context, added, removed, filler, fold
}

enum SplitDiffMetrics {
    static let rowHeight: CGFloat = 19
    static let topInset: CGFloat = 6
    static var font: NSFont { NSFont.monospacedSystemFont(ofSize: 12, weight: .regular) }
    static var foldFont: NSFont { NSFont.systemFont(ofSize: 11, weight: .regular) }
    static let minimapWidth: CGFloat = 14
    static let contextRowsAboveFocus: CGFloat = 3

    static func rowTop(_ row: Int) -> CGFloat { topInset + CGFloat(row) * rowHeight }

    static func visibleRows(in rect: NSRect, count: Int) -> Range<Int> {
        guard count > 0 else { return 0..<0 }
        let first = max(0, Int(floor((rect.minY - topInset) / rowHeight)))
        let last = min(count, Int(ceil((rect.maxY - topInset) / rowHeight)))
        return first < last ? first..<last : 0..<0
    }
}

struct SplitDiffSide {
    var attributed = NSAttributedString()
    var styles: [SplitRowStyle] = []
    var numbers: [Int?] = []
    var ranges: [NSRange] = []
}

/// Identity-compared so SwiftUI updates never diff large attributed strings.
final class SplitDiffContent {
    let id = UUID()
    let fileKey: String
    let diffText: String
    let layout: SplitDiffLayout
    let left: SplitDiffSide
    let right: SplitDiffSide

    init(fileKey: String, diffText: String, layout: SplitDiffLayout, left: SplitDiffSide, right: SplitDiffSide) {
        self.fileKey = fileKey
        self.diffText = diffText
        self.layout = layout
        self.left = left
        self.right = right
    }

    func withSides(left: SplitDiffSide, right: SplitDiffSide) -> SplitDiffContent {
        SplitDiffContent(fileKey: fileKey, diffText: diffText, layout: layout, left: left, right: right)
    }
}

// MARK: - Painting

private enum SplitPainter {
    static func background(for style: SplitRowStyle, palette: BSidePalette) -> NSColor? {
        switch style {
        case .added: return NSColor(palette.statusSuccess).withAlphaComponent(0.10)
        case .removed: return NSColor(palette.statusError).withAlphaComponent(0.10)
        case .filler: return NSColor(palette.textDisabled).withAlphaComponent(0.07)
        case .fold: return NSColor(palette.surfaceBackground)
        case .context: return nil
        }
    }

    static func paintRows(
        _ styles: [SplitRowStyle], in dirty: NSRect, originY: CGFloat, width: CGFloat, palette: BSidePalette
    ) {
        let separator = NSColor(palette.separator)
        for row in SplitDiffMetrics.visibleRows(in: dirty.offsetBy(dx: 0, dy: -originY), count: styles.count) {
            guard let color = background(for: styles[row], palette: palette) else { continue }
            let rect = NSRect(x: dirty.minX, y: originY + SplitDiffMetrics.rowTop(row), width: width, height: SplitDiffMetrics.rowHeight)
            color.setFill()
            rect.fill()
            if styles[row] == .fold {
                separator.setFill()
                NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
                NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
            }
        }
    }
}

private final class SplitTextView: NSTextView {
    var styles: [SplitRowStyle] = [] { didSet { needsDisplay = true } }
    var palette: BSidePalette = .fallback { didSet { needsDisplay = true } }
    var focusedRows: ClosedRange<Int>? { didSet { if focusedRows != oldValue { needsDisplay = true } } }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        SplitPainter.paintRows(styles, in: rect, originY: 0, width: bounds.width, palette: palette)
        guard let focusedRows, focusedRows.upperBound < styles.count else { return }
        let top = SplitDiffMetrics.rowTop(focusedRows.lowerBound)
        let bottom = SplitDiffMetrics.rowTop(focusedRows.upperBound + 1)
        let outline = NSRect(x: 1, y: top + 0.5, width: bounds.width - 2, height: bottom - top - 1)
        guard outline.intersects(rect) else { return }
        NSColor(palette.accent).withAlphaComponent(0.7).setStroke()
        let path = NSBezierPath(rect: outline)
        path.lineWidth = 1
        path.stroke()
    }
}

private final class SplitGutterView: NSView {
    weak var scrollView: NSScrollView?
    var styles: [SplitRowStyle] = []
    var numbers: [Int?] = []
    var palette: BSidePalette = .fallback { didSet { needsDisplay = true } }

    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    private static let padding: CGFloat = 8
    private static let barWidth: CGFloat = 3

    override var isFlipped: Bool { true }

    var preferredWidth: CGFloat {
        let digits = max(2, String(numbers.compactMap { $0 }.max() ?? 0).count)
        let sample = String(repeating: "0", count: digits) as NSString
        return ceil(sample.size(withAttributes: [.font: Self.font]).width) + Self.padding * 2 + Self.barWidth
    }

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func observe(_ clip: NSClipView) {
        NotificationCenter.default.addObserver(
            self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: clip
        )
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func scrolled() { needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(palette.surfaceBackground).setFill()
        bounds.fill()
        let scrollY = scrollView?.contentView.bounds.origin.y ?? 0
        let visible = SplitDiffMetrics.visibleRows(in: NSRect(x: 0, y: scrollY, width: 1, height: bounds.height), count: styles.count)
        let attributes: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: NSColor(palette.textDisabled)]
        let numberMaxX = bounds.width - Self.padding - Self.barWidth
        for row in visible {
            let top = SplitDiffMetrics.rowTop(row) - scrollY
            let rowRect = NSRect(x: 0, y: top, width: bounds.width, height: SplitDiffMetrics.rowHeight)
            if let tint = SplitPainter.background(for: styles[row], palette: palette), styles[row] != .fold {
                tint.setFill()
                rowRect.fill()
            }
            switch styles[row] {
            case .added, .removed:
                (styles[row] == .added ? NSColor(palette.statusSuccess) : NSColor(palette.statusError)).setFill()
                NSRect(x: bounds.width - Self.barWidth, y: top, width: Self.barWidth, height: SplitDiffMetrics.rowHeight).fill()
            case .fold:
                NSColor(palette.surfaceBackground).setFill()
                rowRect.fill()
                NSColor(palette.separator).setFill()
                NSRect(x: 0, y: top, width: bounds.width, height: 1).fill()
                NSRect(x: 0, y: top + SplitDiffMetrics.rowHeight - 1, width: bounds.width, height: 1).fill()
            case .context, .filler: break
            }
            guard row < numbers.count, let number = numbers[row] else { continue }
            let string = String(number) as NSString
            let size = string.size(withAttributes: attributes)
            string.draw(at: NSPoint(x: numberMaxX - size.width, y: top + (SplitDiffMetrics.rowHeight - size.height) / 2), withAttributes: attributes)
        }
    }
}

private final class SplitMinimapView: NSView {
    private struct Mark {
        let start: Int
        let length: Int
        let isLeft: Bool
        let isAdded: Bool
    }

    var onJump: ((CGFloat) -> Void)?
    var palette: BSidePalette = .fallback { didSet { needsDisplay = true } }
    var viewport: ClosedRange<CGFloat> = 0...1 { didSet { if viewport != oldValue { needsDisplay = true } } }
    var focusedRows: ClosedRange<Int>? { didSet { if focusedRows != oldValue { needsDisplay = true } } }
    private var rowCount = 0
    private var marks: [Mark] = []

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Change overview")
        toolTip = "Overview of changes in this file. Click to jump."
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(left: [SplitRowStyle], right: [SplitRowStyle]) {
        rowCount = left.count
        marks = Self.marks(left, isLeft: true) + Self.marks(right, isLeft: false)
        needsDisplay = true
    }

    private static func marks(_ styles: [SplitRowStyle], isLeft: Bool) -> [Mark] {
        var result: [Mark] = []
        var start: Int?
        let target: SplitRowStyle = isLeft ? .removed : .added
        for (index, style) in styles.enumerated() {
            if style == target, start == nil { start = index }
            if style != target, let begin = start {
                result.append(Mark(start: begin, length: index - begin, isLeft: isLeft, isAdded: !isLeft))
                start = nil
            }
        }
        if let begin = start { result.append(Mark(start: begin, length: styles.count - begin, isLeft: isLeft, isAdded: !isLeft)) }
        return result
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(palette.surfaceBackground).setFill()
        bounds.fill()
        NSColor(palette.separator).setFill()
        NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill()
        guard rowCount > 0 else { return }
        let scale = bounds.height / CGFloat(rowCount)
        let half = (bounds.width - 3) / 2
        for mark in marks {
            (mark.isAdded ? NSColor(palette.statusSuccess) : NSColor(palette.statusError)).withAlphaComponent(0.85).setFill()
            NSRect(
                x: 2 + (mark.isLeft ? 0 : half), y: CGFloat(mark.start) * scale,
                width: half, height: max(2, CGFloat(mark.length) * scale)
            ).fill()
        }
        if let focusedRows {
            NSColor(palette.accent).setStroke()
            let rect = NSRect(
                x: 1.5, y: CGFloat(focusedRows.lowerBound) * scale - 1,
                width: bounds.width - 2, height: max(4, CGFloat(focusedRows.count) * scale + 2)
            )
            let path = NSBezierPath(rect: rect)
            path.lineWidth = 1
            path.stroke()
        }
        NSColor(palette.textPrimary).withAlphaComponent(0.10).setFill()
        NSRect(x: 1, y: viewport.lowerBound * bounds.height, width: bounds.width - 1, height: max(4, (viewport.upperBound - viewport.lowerBound) * bounds.height)).fill()
    }

    override func mouseDown(with event: NSEvent) { jump(to: event) }
    override func mouseDragged(with event: NSEvent) { jump(to: event) }

    private func jump(to event: NSEvent) {
        let y = convert(event.locationInWindow, from: nil).y
        onJump?(min(max(0, y / max(1, bounds.height)), 1))
    }
}

// MARK: - Container

@MainActor
final class SplitDiffContainerView: NSView {
    private let leftScroll = NSScrollView()
    private let rightScroll = NSScrollView()
    private let leftText = SplitTextView.make()
    private let rightText = SplitTextView.make()
    private let leftGutter = SplitGutterView()
    private let rightGutter = SplitGutterView()
    private let minimap = SplitMinimapView()
    private let divider = NSView()
    private var isSyncingScroll = false
    private var appliedContentID: UUID?
    private var appliedFileKey: String?
    private var appliedFocus: ClosedRange<Int>?
    private var palette: BSidePalette = .fallback
    private var rowCount = 0

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for (scroll, text, gutter, isRight) in [(leftScroll, leftText, leftGutter, false), (rightScroll, rightText, rightGutter, true)] {
            scroll.documentView = text
            scroll.hasVerticalScroller = isRight
            scroll.hasHorizontalScroller = true
            scroll.autohidesScrollers = true
            scroll.drawsBackground = true
            gutter.scrollView = scroll
            gutter.observe(scroll.contentView)
            scroll.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(clipScrolled(_:)), name: NSView.boundsDidChangeNotification, object: scroll.contentView
            )
            addSubview(scroll)
            addSubview(gutter)
        }
        divider.wantsLayer = true
        addSubview(divider)
        addSubview(minimap)
        minimap.onJump = { [weak self] fraction in self?.jump(toFraction: fraction) }
        leftText.setAccessibilityLabel("Original file")
        rightText.setAccessibilityLabel("Modified file")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { NotificationCenter.default.removeObserver(self) }

    func apply(content: SplitDiffContent, focus: ClosedRange<Int>?, palette: BSidePalette) {
        applyPalette(palette)
        let contentChanged = content.id != appliedContentID
        if contentChanged {
            appliedContentID = content.id
            rowCount = content.layout.rows.count
            for (text, gutter, side) in [(leftText, leftGutter, content.left), (rightText, rightGutter, content.right)] {
                text.styles = side.styles
                text.textStorage?.setAttributedString(side.attributed)
                gutter.styles = side.styles
                gutter.numbers = side.numbers
                gutter.needsDisplay = true
            }
            minimap.update(left: content.left.styles, right: content.right.styles)
            needsLayout = true
            if content.fileKey != appliedFileKey, focus == nil { scrollToStart() }
            appliedFileKey = content.fileKey
            updateAccessibility(content)
        }
        leftText.focusedRows = focus
        rightText.focusedRows = focus
        minimap.focusedRows = focus
        if let focus, contentChanged || focus != appliedFocus { scrollToRow(focus.lowerBound) }
        appliedFocus = focus
        updateViewport()
    }

    private func applyPalette(_ palette: BSidePalette) {
        self.palette = palette
        let background = NSColor(palette.windowBackground)
        for (scroll, text, gutter) in [(leftScroll, leftText, leftGutter), (rightScroll, rightText, rightGutter)] {
            scroll.backgroundColor = background
            text.backgroundColor = background
            text.palette = palette
            text.selectedTextAttributes = [
                .backgroundColor: NSColor(palette.selectionBackground),
                .foregroundColor: NSColor(palette.selectionForeground),
            ]
            gutter.palette = palette
        }
        minimap.palette = palette
        divider.layer?.backgroundColor = NSColor(palette.separator).cgColor
    }

    private func updateAccessibility(_ content: SplitDiffContent) {
        let removed = content.left.styles.filter { $0 == .removed }.count
        let added = content.right.styles.filter { $0 == .added }.count
        leftText.setAccessibilityLabel("Original file, \(removed) removed line\(removed == 1 ? "" : "s")")
        rightText.setAccessibilityLabel("Modified file, \(added) added line\(added == 1 ? "" : "s")")
    }

    override func layout() {
        super.layout()
        let minimapWidth = SplitDiffMetrics.minimapWidth
        let available = bounds.width - minimapWidth - 1
        let half = floor(available / 2)
        let leftGutterWidth = leftGutter.preferredWidth.rounded()
        let rightGutterWidth = rightGutter.preferredWidth.rounded()
        leftGutter.frame = NSRect(x: 0, y: 0, width: leftGutterWidth, height: bounds.height)
        leftScroll.frame = NSRect(x: leftGutterWidth, y: 0, width: max(0, half - leftGutterWidth), height: bounds.height)
        divider.frame = NSRect(x: half, y: 0, width: 1, height: bounds.height)
        rightGutter.frame = NSRect(x: half + 1, y: 0, width: rightGutterWidth, height: bounds.height)
        rightScroll.frame = NSRect(
            x: half + 1 + rightGutterWidth, y: 0,
            width: max(0, available - half - rightGutterWidth), height: bounds.height
        )
        minimap.frame = NSRect(x: bounds.width - minimapWidth, y: 0, width: minimapWidth, height: bounds.height)
        for (scroll, text) in [(leftScroll, leftText), (rightScroll, rightText)] {
            text.minSize = NSSize(width: scroll.contentSize.width, height: 0)
            if text.frame.width < scroll.contentSize.width { text.setFrameSize(NSSize(width: scroll.contentSize.width, height: text.frame.height)) }
        }
        updateViewport()
    }

    @objc private func clipScrolled(_ notification: Notification) {
        guard !isSyncingScroll, let source = notification.object as? NSClipView else { return }
        let target = source === leftScroll.contentView ? rightScroll : leftScroll
        isSyncingScroll = true
        target.contentView.scroll(to: NSPoint(x: target.contentView.bounds.origin.x, y: source.bounds.origin.y))
        target.reflectScrolledClipView(target.contentView)
        isSyncingScroll = false
        updateViewport()
    }

    private func updateViewport() {
        let total = SplitDiffMetrics.rowTop(rowCount) + SplitDiffMetrics.topInset
        guard total > 0 else { return }
        let clip = rightScroll.contentView.bounds
        let start = min(max(0, clip.origin.y / total), 1)
        minimap.viewport = start...min(1, start + clip.height / total)
    }

    private func jump(toFraction fraction: CGFloat) {
        let total = SplitDiffMetrics.rowTop(rowCount) + SplitDiffMetrics.topInset
        scroll(toY: fraction * total - rightScroll.contentView.bounds.height / 2)
    }

    private func scrollToRow(_ row: Int) {
        let y = SplitDiffMetrics.rowTop(row) - SplitDiffMetrics.rowHeight * SplitDiffMetrics.contextRowsAboveFocus
        DispatchQueue.main.async { [weak self] in self?.scroll(toY: y) }
    }

    private func scrollToStart() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            for scroll in [leftScroll, rightScroll] {
                scroll.contentView.scroll(to: .zero)
                scroll.reflectScrolledClipView(scroll.contentView)
            }
        }
    }

    private func scroll(toY y: CGFloat) {
        let clip = rightScroll.contentView
        let total = SplitDiffMetrics.rowTop(rowCount) + SplitDiffMetrics.topInset
        let clamped = min(max(0, y), max(0, total - clip.bounds.height))
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: clamped))
        rightScroll.reflectScrolledClipView(clip)
    }
}

private extension SplitTextView {
    static func make() -> SplitTextView {
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = true
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = false
        container.lineFragmentPadding = 6
        layoutManager.addTextContainer(container)
        let view = SplitTextView(frame: .zero, textContainer: container)
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = false
        view.drawsBackground = true
        view.textContainerInset = NSSize(width: 0, height: SplitDiffMetrics.topInset)
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.isHorizontallyResizable = true
        view.isVerticallyResizable = true
        view.autoresizingMask = []
        return view
    }
}

struct SplitDiffRepresentable: NSViewRepresentable {
    let content: SplitDiffContent
    let palette: BSidePalette
    let focusedRows: ClosedRange<Int>?

    func makeNSView(context: Context) -> SplitDiffContainerView {
        let view = SplitDiffContainerView()
        view.apply(content: content, focus: focusedRows, palette: palette)
        return view
    }

    func updateNSView(_ view: SplitDiffContainerView, context: Context) {
        view.apply(content: content, focus: focusedRows, palette: palette)
    }
}

// MARK: - Content building

@MainActor
enum SplitDiffContentBuilder {
    enum Side {
        case left, right

        func cell(_ row: SplitDiffRow) -> SplitDiffRow.Cell? { self == .left ? row.left : row.right }
    }

    static func plain(rows: [UnifiedDiffRenderer.Row], diffText: String, filePath: String, palette: BSidePalette) -> SplitDiffContent {
        let layout = SplitDiffPairing.layout(for: rows)
        var left = build(.left, layout.rows, palette: palette)
        var right = build(.right, layout.rows, palette: palette)
        if rows.count <= DiffSyntaxHighlighter.maxHighlightableRowCount {
            applyWordHighlights(rows: rows, layout: layout, left: &left, right: &right, palette: palette)
        }
        return SplitDiffContent(fileKey: filePath, diffText: diffText, layout: layout, left: left, right: right)
    }

    static func highlighted(_ content: SplitDiffContent, filePath: String, palette: BSidePalette) async -> SplitDiffContent? {
        let rows = content.layout.rows
        guard rows.count <= DiffSyntaxHighlighter.maxHighlightableRowCount else { return nil }
        let language = DiffLanguageDetector.language(forPath: filePath)
        var sides: [SplitDiffSide] = []
        for (side, original) in [(Side.left, content.left), (Side.right, content.right)] {
            let indices = rows.indices.filter { side.cell(rows[$0]) != nil }
            var updated = original
            if !indices.isEmpty {
                let text = indices.map { side.cell(rows[$0])!.text.replacingOccurrences(of: "\r", with: "") }.joined(separator: "\n")
                let runs = await SyntaxHighlighter.shared.colorRuns(for: text, language: language, isDark: palette.isDark)
                guard !Task.isCancelled else { return nil }
                if let runs {
                    let colored = NSMutableAttributedString(attributedString: original.attributed)
                    let lengths = rows.map { ((side.cell($0)?.text ?? "") as NSString).length }
                    DiffSyntaxHighlighter.applyColorRuns(runs, toRowIndices: indices, rowTextLengths: lengths, rowRanges: original.ranges, in: colored)
                    updated.attributed = colored
                }
            }
            sides.append(updated)
        }
        return content.withSides(left: sides[0], right: sides[1])
    }

    private static func build(_ side: Side, _ rows: [SplitDiffRow], palette: BSidePalette) -> SplitDiffSide {
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = SplitDiffMetrics.rowHeight
        paragraph.maximumLineHeight = SplitDiffMetrics.rowHeight
        paragraph.lineBreakMode = .byClipping
        let font = SplitDiffMetrics.font
        let lift = (SplitDiffMetrics.rowHeight - (font.ascender - font.descender + font.leading)) / 2
        let base: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: NSColor(palette.textPrimary), .paragraphStyle: paragraph, .baselineOffset: lift,
        ]
        let result = NSMutableAttributedString()
        var built = SplitDiffSide()
        for (index, row) in rows.enumerated() {
            if index > 0 { result.append(NSAttributedString(string: "\n", attributes: base)) }
            let start = result.length
            if let fold = row.fold {
                var attributes = base
                attributes[.font] = SplitDiffMetrics.foldFont
                attributes[.foregroundColor] = NSColor(palette.textDisabled)
                result.append(NSAttributedString(string: side == .left ? fold.label : " ", attributes: attributes))
                built.styles.append(.fold)
                built.numbers.append(nil)
            } else if let cell = side.cell(row) {
                result.append(NSAttributedString(string: cell.text.isEmpty ? " " : cell.text, attributes: base))
                built.styles.append(cell.isChanged ? (side == .left ? .removed : .added) : .context)
                built.numbers.append(cell.number)
            } else {
                result.append(NSAttributedString(string: " ", attributes: base))
                built.styles.append(.filler)
                built.numbers.append(nil)
            }
            built.ranges.append(NSRange(location: start, length: result.length - start))
        }
        built.attributed = result
        return built
    }

    private static func applyWordHighlights(
        rows: [UnifiedDiffRenderer.Row], layout: SplitDiffLayout, left: inout SplitDiffSide, right: inout SplitDiffSide, palette: BSidePalette
    ) {
        let leftText = NSMutableAttributedString(attributedString: left.attributed)
        let rightText = NSMutableAttributedString(attributedString: right.attributed)
        let removedWord = NSColor(palette.statusError).withAlphaComponent(0.32)
        let addedWord = NSColor(palette.statusSuccess).withAlphaComponent(0.32)
        var budget = DiffWordHighlights.comparisonBudget
        for pair in DiffWordHighlights.pairs(in: rows) {
            guard let highlights = DiffWordHighlights.highlights(old: rows[pair.removed].text, new: rows[pair.added].text, budget: &budget) else { continue }
            let leftRange = left.ranges[layout.rowForUnified[pair.removed]]
            let rightRange = right.ranges[layout.rowForUnified[pair.added]]
            for (ranges, target, row, color) in [(highlights.old, leftText, leftRange, removedWord), (highlights.new, rightText, rightRange, addedWord)] {
                for range in ranges where NSMaxRange(range) <= row.length {
                    target.addAttribute(.backgroundColor, value: color, range: NSRange(location: row.location + range.location, length: range.length))
                }
            }
        }
        left.attributed = leftText
        right.attributed = rightText
    }
}
