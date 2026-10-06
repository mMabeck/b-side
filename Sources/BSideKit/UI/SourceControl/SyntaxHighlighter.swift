import AppKit
import JavaScriptCore

/// Runs the vendored highlight.js (`Resources/highlightjs`) in one JavaScriptCore context and turns its HTML into colour runs.
actor SyntaxHighlighter {
    static let shared = SyntaxHighlighter()

    private var context: JSContext?

    /// One array of runs per `\n`-separated line, in UTF-16 offsets relative to that line's start. Nil if highlighting failed.
    func colorRuns(for code: String, language: String?, isDark: Bool) -> [[DiffSyntaxHighlighter.LineColorRun]]? {
        guard !code.isEmpty, let hljs = loadedHLJS() else { return nil }
        let result = if let language {
            hljs.invokeMethod("highlight", withArguments: [code, ["language": language, "ignoreIllegals": true]])
        } else {
            hljs.invokeMethod("highlightAuto", withArguments: [code])
        }
        context?.exception = nil
        guard let value = result?.forProperty("value"), value.isString, let html = value.toString() else { return nil }
        var walker = SpanWalker(theme: isDark ? .dark : .light)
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

/// Walks highlight.js's `<span class="hljs-…">` HTML, tracking the colour of the innermost span, and records runs per line.
private struct SpanWalker {
    let theme: Theme
    private(set) var lines: [[DiffSyntaxHighlighter.LineColorRun]] = [[]]
    private var column = 0
    private var colors: [NSColor] = []

    init(theme: Theme) {
        self.theme = theme
    }

    mutating func consume(_ html: String) {
        let pieces = html.components(separatedBy: "<")
        append(Self.unescaped(pieces[0]))
        for piece in pieces.dropFirst() {
            let parts = piece.split(separator: ">", maxSplits: 1, omittingEmptySubsequences: false)
            guard let tag = parts.first else { continue }
            if tag == "/span" {
                _ = colors.popLast()
            } else if tag.hasPrefix("span") {
                colors.append(theme.color(forSpanClasses: Self.classNames(inTag: tag)) ?? colors.last ?? theme.base)
            }
            if parts.count > 1 { append(Self.unescaped(String(parts[1]))) }
        }
    }

    private mutating func append(_ text: String) {
        let color = colors.last ?? theme.base
        for (index, segment) in text.components(separatedBy: "\n").enumerated() {
            if index > 0 {
                lines.append([])
                column = 0
            }
            let length = segment.utf16.count
            guard length > 0 else { continue }
            if let last = lines[lines.count - 1].last, last.color == color, NSMaxRange(last.range) == column {
                lines[lines.count - 1][lines[lines.count - 1].count - 1] = .init(
                    range: NSRange(location: last.range.location, length: last.range.length + length), color: color
                )
            } else {
                lines[lines.count - 1].append(.init(range: NSRange(location: column, length: length), color: color))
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

/// The Xcode highlight.js theme, in its light and dark variants.
private struct Theme {
    let base: NSColor
    private let colorsByClass: [String: NSColor]
    private let classTitle: NSColor?

    static let light = Theme(isDark: false)
    static let dark = Theme(isDark: true)

    func color(forSpanClasses classes: [String]) -> NSColor? {
        if let classTitle, classes.contains("hljs-title"), classes.contains("class_") { return classTitle }
        return classes.reversed().lazy.compactMap { colorsByClass[$0] }.first
    }

    private init(isDark: Bool) {
        base = Self.color(isDark ? 0xFFFFFF : 0x000000)
        classTitle = isDark ? nil : Self.color(0x5C2699)
        var colorsByClass: [String: NSColor] = [:]
        for entry in Self.entries {
            guard let hex = isDark ? entry.dark : entry.light else { continue }
            for name in entry.classes { colorsByClass["hljs-" + name] = Self.color(hex) }
        }
        self.colorsByClass = colorsByClass
    }

    private static func color(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }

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
