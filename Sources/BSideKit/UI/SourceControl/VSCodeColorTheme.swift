import AppKit

struct VSCodeColorThemeInfo: Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let label: String
    let url: URL
    let isDark: Bool
}

enum VSCodeColorThemeCatalog {
    static func discover(home: URL, builtInExtensions: URL) -> [VSCodeColorThemeInfo] {
        var themes = VSCodeExtensions.userContributions("themes", home: home).compactMap(info)
        for theme in VSCodeExtensions.builtInContributions("themes", in: builtInExtensions).compactMap(info)
        where !themes.contains(where: { $0.id == theme.id }) {
            themes.append(theme)
        }
        return themes.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    private static func info(_ contribution: VSCodeExtensions.Contribution) -> VSCodeColorThemeInfo? {
        guard let label = contribution.entry["label"] as? String, let path = contribution.entry["path"] as? String
        else { return nil }
        let uiTheme = contribution.entry["uiTheme"] as? String ?? "vs-dark"
        return VSCodeColorThemeInfo(
            id: contribution.entry["id"] as? String ?? label, label: label,
            url: contribution.url(forPath: path), isDark: uiTheme == "vs-dark" || uiTheme == "hc-black")
    }
}

/// A VS Code colour theme's editor foreground and TextMate token rules.
struct VSCodeColorTheme: Sendable {
    struct Rule: Sendable {
        let selector: String
        let foreground: NSColor?
        let fontStyle: SyntaxFontStyle?
    }

    var foreground: NSColor?
    var rules: [Rule] = []

    init(rules: [Rule] = [], foreground: NSColor? = nil) {
        self.rules = rules
        self.foreground = foreground
    }

    init?(contentsOf url: URL) {
        guard let loaded = Self.load(url, depth: 0) else { return nil }
        self = loaded
    }

    private static func load(_ url: URL, depth: Int) -> VSCodeColorTheme? {
        guard depth < 8, let data = try? Data(contentsOf: url) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: JSONC.stripped(data)) as? [String: Any] else {
            return tmTheme(data)
        }
        var theme = VSCodeColorTheme()
        if let include = json["include"] as? String,
            let parent = load(URL(fileURLWithPath: include, relativeTo: url.deletingLastPathComponent()).standardizedFileURL, depth: depth + 1)
        {
            theme = parent
        }
        if let hex = (json["colors"] as? [String: Any])?["editor.foreground"] as? String, let color = color(hex: hex) {
            theme.foreground = color
        }
        switch json["tokenColors"] {
        case let entries as [[String: Any]]:
            theme.append(entries)
        case let path as String:
            let target = URL(fileURLWithPath: path, relativeTo: url.deletingLastPathComponent()).standardizedFileURL
            if let nested = load(target, depth: depth + 1) { theme.append(nested) }
        default: break
        }
        return theme
    }

    private static func tmTheme(_ data: Data) -> VSCodeColorTheme? {
        guard let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
            let settings = plist["settings"] as? [[String: Any]]
        else { return nil }
        var theme = VSCodeColorTheme()
        theme.append(settings)
        return theme
    }

    private mutating func append(_ other: VSCodeColorTheme) {
        rules += other.rules
        foreground = other.foreground ?? foreground
    }

    private mutating func append(_ entries: [[String: Any]]) {
        for entry in entries {
            guard let settings = entry["settings"] as? [String: Any] else { continue }
            let color = (settings["foreground"] as? String).flatMap(Self.color(hex:))
            let style = (settings["fontStyle"] as? String).map(SyntaxFontStyle.init(fontStyle:))
            let selectors: [String]
            switch entry["scope"] {
            case let text as String: selectors = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            case let list as [String]: selectors = list.flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
            default:
                if color != nil { foreground = foreground ?? color }
                continue
            }
            for selector in selectors where !selector.isEmpty && !selector.contains(" ") {
                rules.append(Rule(selector: selector, foreground: color, fontStyle: style))
            }
        }
    }

    /// TextMate precedence: the longest selector that is a dot-prefix of `scope` wins, later rules break ties.
    func style(forScope scope: String) -> (color: NSColor?, fontStyle: SyntaxFontStyle)? {
        let matching = rules.enumerated().filter { _, rule in
            scope == rule.selector || scope.hasPrefix(rule.selector + ".")
        }.sorted {
            ($0.element.selector.count, $0.offset) > ($1.element.selector.count, $1.offset)
        }.map(\.element)
        let color = matching.lazy.compactMap(\.foreground).first
        let fontStyle = matching.lazy.compactMap(\.fontStyle).first
        guard color != nil || fontStyle != nil else { return nil }
        return (color, fontStyle ?? [])
    }

    static func color(hex: String) -> NSColor? {
        var digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        if digits.count == 3 || digits.count == 4 { digits = digits.map { "\($0)\($0)" }.joined() }
        guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
        let hasAlpha = digits.count == 8
        let shift: UInt64 = hasAlpha ? 8 : 0
        return NSColor(
            srgbRed: CGFloat(value >> (16 + shift) & 0xFF) / 255, green: CGFloat(value >> (8 + shift) & 0xFF) / 255,
            blue: CGFloat(value >> shift & 0xFF) / 255, alpha: hasAlpha ? CGFloat(value & 0xFF) / 255 : 1)
    }

    /// Candidate TextMate scopes per highlight.js class, most specific first.
    static let scopesByClass: [String: [String]] = [
        "keyword": ["keyword", "storage.type", "storage.modifier", "keyword.control"],
        "built_in": ["support.function", "support.type", "support.class"],
        "builtin-name": ["support.function", "support.type"],
        "type": ["entity.name.type", "support.type", "storage.type"],
        "literal": ["constant.language", "constant"],
        "number": ["constant.numeric", "constant"],
        "string": ["string", "string.quoted"],
        "meta-string": ["string"],
        "regexp": ["string.regexp", "string"],
        "symbol": ["constant.other.symbol", "constant.character", "constant"],
        "char.escape": ["constant.character.escape", "string"],
        "comment": ["comment"],
        "doctag": ["comment.block.documentation", "comment", "keyword"],
        "quote": ["markup.quote", "comment"],
        "title": ["entity.name.function", "entity.name"],
        "title.function": ["entity.name.function", "support.function"],
        "title.class": ["entity.name.class", "entity.name.type", "support.class"],
        "variable": ["variable"],
        "variable.language": ["variable.language", "variable"],
        "variable.constant": ["variable.other.constant", "constant", "variable"],
        "template-variable": ["variable", "variable.other"],
        "params": ["variable.parameter"],
        "attr": ["entity.other.attribute-name", "support.type.property-name", "variable.other.property"],
        "attribute": ["entity.other.attribute-name"],
        "property": ["variable.other.property", "support.type.property-name"],
        "tag": ["entity.name.tag", "punctuation.definition.tag"],
        "name": ["entity.name.tag"],
        "selector-tag": ["entity.name.tag"],
        "selector-id": ["entity.other.attribute-name.id", "entity.other.attribute-name"],
        "selector-class": ["entity.other.attribute-name.class", "entity.other.attribute-name"],
        "selector-attr": ["entity.other.attribute-name"],
        "selector-pseudo": ["entity.other.attribute-name.pseudo-class", "entity.other.attribute-name"],
        "meta": ["meta.preprocessor", "keyword.control.directive", "entity.name.function.preprocessor", "storage.type.annotation"],
        "operator": ["keyword.operator"],
        "punctuation": ["punctuation"],
        "subst": ["meta.embedded", "punctuation.section.embedded"],
        "section": ["markup.heading", "entity.name.section"],
        "bullet": ["markup.list", "punctuation.definition.list"],
        "emphasis": ["markup.italic"],
        "strong": ["markup.bold"],
        "link": ["markup.underline.link", "string.other.link"],
        "code": ["markup.inline.raw", "markup.raw"],
        "addition": ["markup.inserted"],
        "deletion": ["markup.deleted"],
    ]

    func syntaxScheme(id: String, isDark: Bool) -> SyntaxScheme {
        let base = foreground ?? SyntaxScheme.bSide(isDark: isDark).base
        var styles: [String: SyntaxTokenStyle] = [:]
        for (name, scopes) in Self.scopesByClass {
            for scope in scopes {
                guard let match = style(forScope: scope) else { continue }
                styles[name] = SyntaxTokenStyle(color: match.color ?? base, fontStyle: match.fontStyle)
                break
            }
        }
        styles["subst"] = styles["subst"] ?? SyntaxTokenStyle(color: base)
        return SyntaxScheme(id: id, base: base, styles: styles)
    }
}
