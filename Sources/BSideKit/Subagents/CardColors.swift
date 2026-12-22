import Foundation

/// Pi's theme colours as SGR codes; the defaults follow the Ghostty palette for Pi versions that send none.
public struct CardColors: Sendable, Equatable {
    public var accent = "\u{1B}[35m"
    public var border = "\u{1B}[35m"
    public var muted = "\u{1B}[2m"
    public var dim = "\u{1B}[2m"
    public var toolOutput = ""
    public var warning = "\u{1B}[33m"
    public var error = "\u{1B}[31m"

    public init() {}

    public init(themeColors: JSONValue?) {
        func assign(_ key: String, to path: WritableKeyPath<CardColors, String>) {
            guard let sgr = Self.sgr(hex: themeColors?[key]?.stringValue) else { return }
            self[keyPath: path] = sgr
        }
        assign("accent", to: \.accent)
        assign("borderAccent", to: \.border)
        assign("muted", to: \.muted)
        assign("dim", to: \.dim)
        assign("toolOutput", to: \.toolOutput)
        assign("warning", to: \.warning)
        assign("error", to: \.error)
    }

    private static func sgr(hex: String?) -> String? {
        guard let hex, hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return "\u{1B}[38;2;\(value >> 16);\(value >> 8 & 0xFF);\(value & 0xFF)m"
    }
}
