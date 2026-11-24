import AppKit
import JavaScriptCore

/// Runs the vendored highlight.js (`Resources/highlightjs`) in one JavaScriptCore context and turns its HTML into colour runs.
actor SyntaxHighlighter {
    static let shared = SyntaxHighlighter()

    private var context: JSContext?

    /// One array of runs per `\n`-separated line, in UTF-16 offsets relative to that line's start. Nil if highlighting failed.
    func colorRuns(for code: String, language: String?, isDark: Bool) -> [[DiffSyntaxHighlighter.LineColorRun]]? {
        colorRuns(for: code, language: language, scheme: .bSide(isDark: isDark))
    }

    func colorRuns(for code: String, language: String?, scheme: SyntaxScheme) -> [[DiffSyntaxHighlighter.LineColorRun]]? {
        guard !code.isEmpty, let hljs = loadedHLJS() else { return nil }
        let result = if let language {
            hljs.invokeMethod("highlight", withArguments: [code, ["language": language, "ignoreIllegals": true]])
        } else {
            hljs.invokeMethod("highlightAuto", withArguments: [code])
        }
        context?.exception = nil
        guard let value = result?.forProperty("value"), value.isString, let html = value.toString() else { return nil }
        var walker = SpanWalker(scheme: scheme)
        walker.consume(html)
        return walker.lines
    }

    private func loadedHLJS() -> JSValue? {
        if let hljs = context?.objectForKeyedSubscript("hljs"), !hljs.isUndefined { return hljs }
        guard let directory = BSideKitResources.bundle.url(forResource: "highlightjs", withExtension: nil),
              let context = JSContext() else { return nil }
        let languages = directory.appending(path: "languages")
        let languageFiles = (try? FileManager.default.contentsOfDirectory(at: languages, includingPropertiesForKeys: nil)) ?? []
        let scripts = [directory.appending(path: "highlight.min.js")] + languageFiles.filter { $0.pathExtension == "js" }
        for script in scripts {
            guard let source = try? String(contentsOf: script, encoding: .utf8) else { return nil }
            context.evaluateScript(source)
        }
        self.context = context
        return context.objectForKeyedSubscript("hljs")
    }
}

/// Walks highlight.js's `<span class="hljs-…">` HTML, tracking the style of the innermost span, and records runs per line.
private struct SpanWalker {
    let scheme: SyntaxScheme
    private(set) var lines: [[DiffSyntaxHighlighter.LineColorRun]] = [[]]
    private var column = 0
    private var styles: [SyntaxTokenStyle] = []

    init(scheme: SyntaxScheme) {
        self.scheme = scheme
    }

    mutating func consume(_ html: String) {
        let pieces = html.components(separatedBy: "<")
        append(Self.unescaped(pieces[0]))
        for piece in pieces.dropFirst() {
            let parts = piece.split(separator: ">", maxSplits: 1, omittingEmptySubsequences: false)
            guard let tag = parts.first else { continue }
            if tag == "/span" {
                _ = styles.popLast()
            } else if tag.hasPrefix("span") {
                styles.append(scheme.style(forSpanClasses: Self.classNames(inTag: tag)) ?? styles.last ?? scheme.baseStyle)
            }
            if parts.count > 1 { append(Self.unescaped(String(parts[1]))) }
        }
    }

    private mutating func append(_ text: String) {
        let style = styles.last ?? scheme.baseStyle
        for (index, segment) in text.components(separatedBy: "\n").enumerated() {
            if index > 0 {
                lines.append([])
                column = 0
            }
            let length = segment.utf16.count
            guard length > 0 else { continue }
            if let last = lines[lines.count - 1].last, last.color == style.color, last.fontStyle == style.fontStyle,
                NSMaxRange(last.range) == column
            {
                lines[lines.count - 1][lines[lines.count - 1].count - 1] = .init(
                    range: NSRange(location: last.range.location, length: last.range.length + length),
                    color: style.color, fontStyle: style.fontStyle
                )
            } else {
                lines[lines.count - 1].append(
                    .init(range: NSRange(location: column, length: length), color: style.color, fontStyle: style.fontStyle))
            }
            column += length
        }
    }

    private static func classNames(inTag tag: Substring) -> [String] {
        guard let open = tag.firstIndex(of: "\""), let close = tag.lastIndex(of: "\""), open < close else { return [] }
        return tag[tag.index(after: open)..<close].split(separator: " ").map(String.init)
    }

    private static func unescaped(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
}

struct SyntaxFontStyle: OptionSet, Hashable, Sendable {
    let rawValue: Int
    static let italic = SyntaxFontStyle(rawValue: 1)
    static let bold = SyntaxFontStyle(rawValue: 2)

    init(rawValue: Int) { self.rawValue = rawValue }

    init(fontStyle: String) {
        var style: SyntaxFontStyle = []
        let words = fontStyle.split(separator: " ")
        if words.contains("italic") { style.insert(.italic) }
        if words.contains("bold") { style.insert(.bold) }
        self = style
    }
}

struct SyntaxTokenStyle: Sendable {
    var color: NSColor
    var fontStyle: SyntaxFontStyle = []
}

/// Colours (and italic/bold) for highlight.js token classes; `id` identifies the source for change detection.
struct SyntaxScheme: Sendable, Equatable {
    let id: String
    let base: NSColor
    /// Keyed by class name without the `hljs-` prefix; `title.class`, `variable.language` etc. for modified classes.
    let styles: [String: SyntaxTokenStyle]

    var baseStyle: SyntaxTokenStyle { SyntaxTokenStyle(color: base) }

    static func == (lhs: SyntaxScheme, rhs: SyntaxScheme) -> Bool { lhs.id == rhs.id }

    func style(forSpanClasses classes: [String]) -> SyntaxTokenStyle? {
        let names = classes.map { $0.hasPrefix("hljs-") ? String($0.dropFirst(5)) : $0 }
        if let head = names.first, let modifier = names.dropFirst().first(where: { $0.hasSuffix("_") }),
            let style = styles[head + "." + modifier.trimmingCharacters(in: CharacterSet(charactersIn: "_"))]
        {
            return style
        }
        return names.reversed().lazy.compactMap { styles[$0] }.first
    }

    static func bSide(isDark: Bool) -> SyntaxScheme { isDark ? dark : light }

    private static let light = makeBSide(isDark: false)
    private static let dark = makeBSide(isDark: true)

    private static func makeBSide(isDark: Bool) -> SyntaxScheme {
        var styles: [String: SyntaxTokenStyle] = [:]
        for entry in entries {
            guard let hex = isDark ? entry.dark : entry.light else { continue }
            for name in entry.classes { styles[name] = SyntaxTokenStyle(color: color(hex)) }
        }
        if !isDark { styles["title.class"] = SyntaxTokenStyle(color: color(0x5C2699)) }
        return SyntaxScheme(id: isDark ? "bside-dark" : "bside-light", base: color(isDark ? 0xFFFFFF : 0x000000), styles: styles)
    }

    private static func color(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }

    /// The Xcode highlight.js theme, in its light and dark variants.
    private static let entries: [(classes: [String], light: UInt32?, dark: UInt32?)] = [
        (["comment", "quote"], 0x007400, 0x6C7986),
        (["attribute", "keyword", "literal", "name", "selector-tag", "tag"], 0xAA0D91, 0xFC5FA3),
        (["template-variable", "variable"], 0x3F6E74, 0xFC5FA3),
        (["code", "string"], 0xC41A16, 0xFC6A5D),
        (["meta-string"], nil, 0xFC6A5D),
        (["link", "regexp"], 0x0E0EFF, 0x5482FF),
        (["bullet", "number", "symbol", "title"], 0x1C00CF, 0x41A1C0),
        (["meta", "section"], 0x643820, 0xFC5FA3),
        (["built_in", "params", "type"], 0x5C2699, 0xD0A8FF),
        (["builtin-name"], nil, 0xD0A8FF),
        (["attr"], 0x836C28, 0xBF8555),
        (["subst"], 0x000000, 0xFFFFFF),
        (["selector-class", "selector-id"], 0x9B703F, 0x9B703F),
    ]
}
