import Foundation

public enum ToolCallLineFormatter {
    public static func format(toolName: String, args: [String: JSONValue]) -> String {
        spans(toolName: toolName, args: args).map(\.text).joined()
    }

    /// Mirrors `formatToolCall` in Pi's subagent extension, including which theme colour each part gets.
    public static func spans(toolName: String, args: [String: JSONValue]) -> [ToolCallSpan] {
        func path(default fallback: String) -> String {
            shortenPath(args["file_path"]?.stringValue ?? args["path"]?.stringValue ?? fallback)
        }
        func text(_ key: String, default fallback: String = "") -> String {
            args[key]?.stringValue ?? fallback
        }
        func call(_ argument: String, _ detail: ToolCallSpan? = nil) -> [ToolCallSpan] {
            [ToolCallSpan(.muted, "\(toolName) "), ToolCallSpan(.accent, argument)] + (detail.map { [$0] } ?? [])
        }

        switch toolName {
        case "bash":
            let description = text("description").trimmingCharacters(in: .whitespacesAndNewlines)
            let preview = description.isEmpty ? clip(text("command", default: "..."), 60) : clip(description, 80)
            return [ToolCallSpan(.muted, "$ "), ToolCallSpan(.output, preview)]
        case "read":
            return call(path(default: "..."), readRange(args).map { ToolCallSpan(.warning, $0) })
        case "search":
            let kind = text("kind", default: "any")
            return call("/\(clip(text("query"), 80))/", kind == "any" ? nil : ToolCallSpan(.detail, " [\(kind)]"))
        case "code_tree":
            return call(path(default: "."), args["depth"]?.intValue.map { ToolCallSpan(.detail, " depth=\($0)") })
        case "web_search":
            return call("\"\(clip(text("query"), 80))\"")
        case "web_browse":
            return call(clip(text("command", default: "..."), 80))
        case "subagent":
            return call(text("agent", default: "?"), ToolCallSpan(.detail, ": \(text("taskName", default: "..."))"))
        case "write":
            let lines = text("content").components(separatedBy: "\n").count
            return call(path(default: "..."), lines > 1 ? ToolCallSpan(.detail, " (\(lines) lines)") : nil)
        case "edit":
            return call(path(default: "..."))
        case "ls":
            return call(path(default: "."))
        case "find":
            return call(text("pattern", default: "*"), ToolCallSpan(.detail, " in \(path(default: "."))"))
        case "grep":
            return call("/\(text("pattern"))/", ToolCallSpan(.detail, " in \(path(default: "."))"))
        default:
            return [ToolCallSpan(.accent, toolName), ToolCallSpan(.detail, " \(clip(jsonPreview(args), 120))")]
        }
    }

    private static func readRange(_ args: [String: JSONValue]) -> String? {
        if let symbol = args["symbol"]?.stringValue { return "::\(symbol)" }
        guard args["offset"] != nil || args["limit"] != nil else { return nil }
        let start = args["offset"]?.intValue ?? 1
        guard let limit = args["limit"]?.intValue else { return ":\(start)" }
        return ":\(start)-\(start + limit - 1)"
    }

    static func clip(_ text: String, _ max: Int) -> String {
        text.count > max ? "\(text.prefix(max))..." : text
    }

    static func shortenPath(_ path: String) -> String {
        let home = NSHomeDirectory()
        guard path.hasPrefix(home) else { return path }
        return "~" + path.dropFirst(home.count)
    }

    private static func jsonPreview(_ args: [String: JSONValue]) -> String {
        let sortedKeys = args.keys.sorted()
        let pairs = sortedKeys.map { key -> String in
            "\"\(key)\":\(jsonPreview(args[key]!))"
        }
        return "{\(pairs.joined(separator: ","))}"
    }

    private static func jsonPreview(_ value: JSONValue) -> String {
        switch value {
        case let .string(value): return "\"\(value)\""
        case let .number(value):
            return value.truncatingRemainder(dividingBy: 1) == 0
                ? String(Int(value)) : String(value)
        case let .bool(value): return value ? "true" : "false"
        case let .object(value):
            let pairs = value.keys.sorted().map { "\"\($0)\":\(jsonPreview(value[$0]!))" }
            return "{\(pairs.joined(separator: ","))}"
        case let .array(value):
            return "[\(value.map(jsonPreview).joined(separator: ","))]"
        case .null: return "null"
        }
    }
}
