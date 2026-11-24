import SwiftUI

public struct ContentView: View {
    @ObservedObject private var layout = WindowLayoutState.shared
    @ObservedObject private var theme = GhosttyResolvedTheme.shared

    @State private var contentSize = CGSize(width: 1000, height: 600)
    private var store: ProjectsStore
    private let editorLauncher = EditorLauncher()

    public init(store: ProjectsStore) {
        self.store = store
    }

    private var columnVisibility: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { layout.leftSidebarCollapsed ? .detailOnly : .all },
            set: { newValue in
                let collapsed = newValue == .detailOnly
                if collapsed != layout.leftSidebarCollapsed {
                    layout.leftSidebarCollapsed = collapsed
                }
            }
        )
    }

    private var rightSidebarPresented: Binding<Bool> {
        Binding(
            get: { !layout.rightSidebarCollapsed },
            set: { isPresented in
                if isPresented == layout.rightSidebarCollapsed {
                    layout.rightSidebarCollapsed = !isPresented
                }
            }
        )
    }

    private var drawerOpen: Bool {
        layout.isTerminalDrawerOpen(for: store.mainSelection)
    }

    private var windowTitle: String {
        switch store.mainSelection {
        case .task(let task, _): task.name
        case .project(let project): project.displayName
        case .none: "B-Side"
        }
    }

    private var windowSubtitle: String {
        if case .task(_, let project) = store.mainSelection { project.displayName } else { "" }
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: columnVisibility) {
            SidebarView(store: store)
                .navigationSplitViewColumnWidth(min: 220, ideal: 280, max: 420)
        } detail: {
            VStack(spacing: 0) {
                MainAreaView(store: store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .inspector(isPresented: rightSidebarPresented) {
                        RightSidebarView(store: store)
                            .inspectorColumnWidth(min: 260, ideal: 300, max: 480)
                    }

                if drawerOpen {
                    Rectangle().fill(theme.palette.separator).frame(height: 1)
                }
                // Always mounted, collapsed to zero height: removing it would deinit its surface instead of marking it not-visible.
                TerminalDrawerView(store: store, isCollapsed: !drawerOpen)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: drawerOpen ? 160 : 0,
                        maxHeight: drawerOpen ? 240 : 0
                    )
                    .opacity(drawerOpen ? 1 : 0)
                    .allowsHitTesting(drawerOpen)
                    .clipped()
            }
            .navigationTitle(windowTitle)
            .navigationSubtitle(windowSubtitle)
            .toolbar {
                ToolbarSpacer(.flexible)
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        if let folder = EditorCommands.targetFolder(selection: store.mainSelection) {
                            NSWorkspace.shared.open(folder)
                        }
                    } label: {
                        Label("Open in Finder", systemImage: "folder")
                    }
                    .disabled(EditorCommands.targetFolder(selection: store.mainSelection) == nil)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        if let folder = EditorCommands.targetFolder(selection: store.mainSelection) {
                            editorLauncher.openFolder(folder)
                        }
                    } label: {
                        Label("Open in VS Code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    .disabled(EditorCommands.targetFolder(selection: store.mainSelection) == nil)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        layout.toggleTerminalDrawer(for: store.mainSelection)
                    } label: {
                        Label(drawerOpen ? "Hide Terminal" : "Show Terminal", systemImage: "terminal")
                    }
                    .disabled(store.mainSelection == .none)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        layout.toggleRightSidebar()
                    } label: {
                        Label(
                            layout.rightSidebarCollapsed ? "Show Right Sidebar" : "Hide Right Sidebar",
                            systemImage: "sidebar.trailing"
                        )
                    }
                }
            }
            .toolbarTooltips(Self.toolbarShortcuts)
        }
        .task {
            store.start()
        }
        .frame(minWidth: 900, minHeight: 600)
        .background(theme.palette.windowBackground)
        .themedWindow(theme.palette)
        .focusedSceneValue(\.projectsStore, store)
        .onGeometryChange(for: CGSize.self, of: \.size) { contentSize = $0 }
        // The sole presentation site for the task-creation sheet; triggers only set `store.pendingTaskCreationProject`.
        .sheet(item: pendingTaskCreationProjectBinding) { project in
            // `project` can be stale if choices were persisted moments earlier; prefer the current store copy.
            TaskCreationView(project: store.projects.first(where: { $0.id == project.id }) ?? project, store: store) {
                store.pendingTaskCreationProject = nil
            }
        }
        .modifier(ChangesOverlayPresenter(task: pendingChangesOverlayTaskBinding, parentContentSize: contentSize))
    }

    private static let toolbarShortcuts: [String: KeyboardShortcut] = [
        "Add Project": ProjectCommandShortcut.addProject,
        "Show Sidebar": WindowLayoutShortcut.leftSidebar,
        "Hide Sidebar": WindowLayoutShortcut.leftSidebar,
        "Open in Finder": EditorShortcut.openInFinder,
        "Open in VS Code": EditorShortcut.openInEditor,
        "Show Terminal": WindowLayoutShortcut.terminalDrawer,
        "Hide Terminal": WindowLayoutShortcut.terminalDrawer,
        "Show Right Sidebar": WindowLayoutShortcut.rightSidebar,
        "Hide Right Sidebar": WindowLayoutShortcut.rightSidebar,
        "Show All Changes": ChangesOverlayShortcut.showAllChanges,
    ]

    private var pendingTaskCreationProjectBinding: Binding<Project?> {
        Binding(
            get: { store.pendingTaskCreationProject },
            set: { store.pendingTaskCreationProject = $0 }
        )
    }

    private var pendingChangesOverlayTaskBinding: Binding<TaskRecord?> {
        Binding(
            get: { store.pendingChangesOverlayTask },
            set: { store.pendingChangesOverlayTask = $0 }
        )
    }
}

// A modifier, so `parentContentSize` is read while the parent's body evaluates; a sheet closure would capture a stale value.
private struct ChangesOverlayPresenter: ViewModifier {
    @Binding var task: TaskRecord?
    let parentContentSize: CGSize
    private let editorLauncher = EditorLauncher()

    func body(content: Content) -> some View {
        content.sheet(item: $task) { task in
            ChangesOverlaySheet(task: task, parentContentSize: parentContentSize) { path in
                editorLauncher.openFile(
                    URL(fileURLWithPath: task.worktreePath).appendingPathComponent(path),
                    in: URL(fileURLWithPath: task.worktreePath)
                )
            }
        }
    }
}
