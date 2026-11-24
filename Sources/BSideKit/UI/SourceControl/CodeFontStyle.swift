import AppKit

/// How diff code is typeset: the body font, the smaller gutter font and the VS Code line spacing.
struct CodeFontStyle: Equatable, @unchecked Sendable {
    var body: NSFont
    var gutter: NSFont
    /// `nil` leaves the font's own ligature behaviour alone.
    var ligatures: Bool?
    var lineSpacing: CGFloat

    static let system = CodeFontStyle(
        body: .monospacedSystemFont(ofSize: 13, weight: .regular),
        gutter: .monospacedDigitSystemFont(ofSize: 11, weight: .regular),
        ligatures: nil, lineSpacing: 0)

    var bodyAttributes: [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [.font: body]
        if let ligatures { attributes[.ligature] = ligatures ? 1 : 0 }
        if lineSpacing > 0 {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = lineSpacing
            attributes[.paragraphStyle] = paragraph
        }
        return attributes
    }
}

/// The `editor.*` font settings from VS Code's `settings.json`, with VS Code's macOS defaults.
struct VSCodeEditorSettings: Equatable, Sendable {
    var fontFamily = "Menlo, Monaco, 'Courier New', monospace"
    var fontSize: Double = 12
    var fontWeight = 400
    var ligatures = false
    /// 0 is automatic; below 8 a multiplier of the font size, otherwise pixels.
    var lineHeight: Double = 0
    var colorTheme: String?

    init() {}

    init(settingsData: Data) {
        let json = (try? JSONSerialization.jsonObject(with: JSONC.stripped(settingsData))) as? [String: Any] ?? [:]
        if let family = json["editor.fontFamily"] as? String, !family.trimmingCharacters(in: .whitespaces).isEmpty {
            fontFamily = family
        }
        if let size = (json["editor.fontSize"] as? NSNumber)?.doubleValue, size > 0 { fontSize = size }
        switch json["editor.fontWeight"] {
        case let text as String:
            fontWeight = text == "bold" ? 700 : Int(text) ?? 400
        case let number as NSNumber:
            fontWeight = number.intValue
        default: break
        }
        switch json["editor.fontLigatures"] {
        case let flag as NSNumber: ligatures = flag.boolValue
        case let features as String: ligatures = !["", "false", "0"].contains(features)
        default: break
        }
        if let height = (json["editor.lineHeight"] as? NSNumber)?.doubleValue, height >= 0 { lineHeight = height }
        colorTheme = json["workbench.colorTheme"] as? String
    }

    /// Comma-separated CSS font list, unquoted and in order.
    static func families(in list: String) -> [String] {
        var families: [String] = []
        var current = ""
        var quote: Character?
        for character in list {
            if let open = quote {
                if character == open { quote = nil } else { current.append(character) }
            } else if character == "'" || character == "\"" {
                quote = character
            } else if character == "," {
                families.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        families.append(current)
        return families.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var lineHeightInPixels: Double {
        if lineHeight == 0 { return (fontSize * 1.5).rounded() }
        return lineHeight < 8 ? lineHeight * fontSize : lineHeight
    }

    func fontStyle(isInstalled: (String) -> NSFont? = Self.installedFont) -> CodeFontStyle {
        let bold = fontWeight >= 600
        var body: NSFont?
        var family: String?
        for name in Self.families(in: fontFamily) {
            if Self.genericFamilies.contains(name.lowercased()) { break }
            if let font = isInstalled(name) {
                body = font
                family = font.familyName
                break
            }
        }
        let size = CGFloat(fontSize)
        let weight = Self.systemWeight(fontWeight)
        let resolved: NSFont
        let gutter: NSFont
        if let body, let family {
            resolved = Self.font(family: family, like: body, bold: bold, size: size)
            gutter = Self.font(family: family, like: body, bold: false, size: max(9, size - 2))
        } else {
            resolved = .monospacedSystemFont(ofSize: size, weight: weight)
            gutter = .monospacedDigitSystemFont(ofSize: max(9, size - 2), weight: .regular)
        }
        let natural = (resolved.ascender - resolved.descender + resolved.leading).rounded(.up)
        return CodeFontStyle(
            body: resolved, gutter: gutter, ligatures: ligatures,
            lineSpacing: max(0, CGFloat(lineHeightInPixels) - natural))
    }

    private static let genericFamilies: Set<String> = [
        "monospace", "sans-serif", "serif", "system-ui", "-apple-system", "ui-monospace",
    ]

    static func installedFont(_ name: String) -> NSFont? {
        if NSFontManager.shared.availableMembers(ofFontFamily: name)?.isEmpty == false {
            return NSFontManager.shared.font(withFamily: name, traits: [], weight: 5, size: 12)
        }
        return NSFont(name: name, size: 12)
    }

    private static func font(family: String, like base: NSFont, bold: Bool, size: CGFloat) -> NSFont {
        if bold, let font = NSFontManager.shared.font(withFamily: family, traits: .boldFontMask, weight: 9, size: size) {
            return font
        }
        return NSFont(descriptor: base.fontDescriptor, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    private static func systemWeight(_ weight: Int) -> NSFont.Weight {
        switch weight {
        case ..<150: .ultraLight
        case ..<250: .light
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        case ..<750: .bold
        case ..<850: .heavy
        default: .black
        }
    }
}
