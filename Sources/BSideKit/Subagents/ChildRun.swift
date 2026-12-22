import Foundation

public enum ChildRunState: Sendable, Equatable {
    case active
    case blocked
    case completed
    case failed
}

/// `spans` are formatted once, on `message_end`; later events only update `state`.
public struct ToolCallRow: Identifiable, Sendable, Equatable {
    public let id: String
    public var name: String
    public var spans: [ToolCallSpan]
    public var state: ToolCallRowState = .running

    public var line: String { spans.map(\.text).joined() }
}

public struct ToolCallSpan: Sendable, Equatable {
    public enum Role: Sendable { case muted, accent, output, detail, warning }

    public let role: Role
    public let text: String

    public init(_ role: Role, _ text: String) {
        self.role = role
        self.text = text
    }
}

public enum ToolCallRowState: Sendable, Equatable {
    case running
    case completed
    case failed
}

public struct ChildRun: Identifiable, Sendable, Equatable {
    public let id: String
    public let taskId: Int64
    public var agent: String
    public var taskLabel: String
    public var openingLine: String?
    public var colors: CardColors
    public var toolCallRows: [ToolCallRow] = []
    public var state: ChildRunState = .active
    public var statistics = RunStatistics()
    public var errorMessage: String?
    public var latestAssistantText: String?
    public let startedAt: Date
    public var endedAt: Date?

    public init(
        id: String,
        taskId: Int64,
        agent: String,
        taskLabel: String,
        openingLine: String? = nil,
        colors: CardColors = CardColors(),
        startedAt: Date = Date()
    ) {
        self.id = id
        self.taskId = taskId
        self.agent = agent
        self.taskLabel = taskLabel
        self.openingLine = openingLine
        self.colors = colors
        self.startedAt = startedAt
    }

    public var toolLines: [String] {
        get { toolCallRows.map(\.line) }
        set {
            toolCallRows = newValue.enumerated().map { offset, line in
                let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
                let spans = [ToolCallSpan(.muted, parts.first ?? "")] + parts.dropFirst().map { ToolCallSpan(.accent, " \($0)") }
                return ToolCallRow(id: "\(offset)", name: "", spans: spans, state: .completed)
            }
        }
    }
}
