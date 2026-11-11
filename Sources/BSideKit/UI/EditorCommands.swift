import SwiftUI

public struct EditorCommands: Commands {
    private var store: ProjectsStore
    @FocusedValue(\.projectsStore) private var focusedStore
    private let launcher = EditorLauncher()

    public init(store: ProjectsStore) {
        self.store = store
    }

    public var body: some Commands {
        CommandGroup(after: .newItem) {
            Group {
                Button("Open in VS Code") {
                    if let folder = Self.targetFolder(selection: store.mainSelection) {
                        launcher.openFolder(folder)
                    }
                }
                .keyboardShortcut(EditorShortcut.openInEditor)
                .disabled(Self.targetFolder(selection: store.mainSelection) == nil)

                Button("Open in Finder") {
                    if let folder = Self.targetFolder(selection: store.mainSelection) {
                        NSWorkspace.shared.open(folder)
                    }
                }
                .keyboardShortcut(EditorShortcut.openInFinder)
                .disabled(Self.targetFolder(selection: store.mainSelection) == nil)
            }
            .disabled(focusedStore == nil)
        }
    }

    static func targetFolder(selection: MainSelection) -> URL? {
        switch selection {
        case .none:
            return nil
        case .project(let project):
            return URL(fileURLWithPath: project.path)
        case .task(let task, _):
            return URL(fileURLWithPath: task.worktreePath)
        }
    }
}

/// Neither has a default Ghostty binding, so no `appOwnedKeybinds` entry is needed.
public enum EditorShortcut {
    public static let openInEditor = KeyboardShortcut("o", modifiers: [.command, .shift])
    public static let openInFinder = KeyboardShortcut("r", modifiers: [.command, .option])
}
