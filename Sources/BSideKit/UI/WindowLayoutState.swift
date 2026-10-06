import SwiftUI

@MainActor
public final class WindowLayoutState: ObservableObject {
    public static let shared = WindowLayoutState()

    @Published public var leftSidebarCollapsed: Bool {
        didSet { defaults.set(leftSidebarCollapsed, forKey: Keys.leftSidebar) }
    }
    @Published public var rightSidebarCollapsed: Bool {
        didSet { defaults.set(rightSidebarCollapsed, forKey: Keys.rightSidebar) }
    }
    @Published public private(set) var openTerminalDrawers: Set<TerminalDrawerKey> {
        didSet { defaults.set(openTerminalDrawers.map(\.rawValue).sorted(), forKey: Keys.openTerminalDrawers) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let leftSidebar = "leftSidebarCollapsed"
        static let rightSidebar = "rightSidebarCollapsed"
        static let openTerminalDrawers = "openTerminalDrawers"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        leftSidebarCollapsed = defaults.object(forKey: Keys.leftSidebar) as? Bool ?? false
        rightSidebarCollapsed = defaults.object(forKey: Keys.rightSidebar) as? Bool ?? false
        let stored = defaults.stringArray(forKey: Keys.openTerminalDrawers) ?? []
        openTerminalDrawers = Set(stored.compactMap(TerminalDrawerKey.init(rawValue:)))
    }

    /// No `withAnimation`: `NavigationSplitView` and `.inspector` animate themselves and a second animation desyncs them.
    public func toggleLeftSidebar() {
        leftSidebarCollapsed.toggle()
    }

    public func toggleRightSidebar() {
        rightSidebarCollapsed.toggle()
    }

    public func isTerminalDrawerOpen(for selection: MainSelection) -> Bool {
        TerminalDrawerKey(selection).map(openTerminalDrawers.contains) ?? false
    }

    public func toggleTerminalDrawer(for selection: MainSelection) {
        guard let key = TerminalDrawerKey(selection) else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            if openTerminalDrawers.remove(key) == nil { openTerminalDrawers.insert(key) }
        }
    }

    func setTerminalDrawer(_ key: TerminalDrawerKey, open: Bool) {
        guard openTerminalDrawers.contains(key) != open else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            if open { openTerminalDrawers.insert(key) } else { openTerminalDrawers.remove(key) }
        }
    }

    /// At launch projects load before tasks, so "not live" doesn't mean deleted.
    func forgetTerminalDrawers(_ removed: Set<TerminalDrawerKey>) {
        guard !openTerminalDrawers.isDisjoint(with: removed) else { return }
        openTerminalDrawers.subtract(removed)
    }
}

public enum TerminalDrawerKey: Hashable, Sendable {
    case task(Int64)
    case project(Int64)

    init?(_ selection: MainSelection) {
        switch selection {
        case .none: return nil
        case .project(let project): guard let id = project.id else { return nil }; self = .project(id)
        case .task(let task, _): guard let id = task.id else { return nil }; self = .task(id)
        }
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: ":")
        guard parts.count == 2, let id = Int64(parts[1]) else { return nil }
        switch parts[0] {
        case "task": self = .task(id)
        case "project": self = .project(id)
        default: return nil
        }
    }

    var rawValue: String {
        switch self {
        case .task(let id): "task:\(id)"
        case .project(let id): "project:\(id)"
        }
    }
}
