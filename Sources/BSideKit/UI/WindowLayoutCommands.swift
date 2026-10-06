import AppKit
import SwiftUI

public struct WindowLayoutCommands: Commands {
    @ObservedObject private var layout = WindowLayoutState.shared
    private var store: ProjectsStore
    @ObservedObject private var drawer = TerminalDrawerModel.shared
    @FocusedValue(\.projectsStore) private var focusedStore

    public init(store: ProjectsStore) {
        self.store = store
    }

    public var body: some Commands {
        CommandGroup(replacing: .sidebar) {
            Group {
                Button(layout.leftSidebarCollapsed ? "Show Left Sidebar" : "Hide Left Sidebar") {
                    // AppKit's own toggle survives rapid repeats; flipping SwiftUI state races the split view's animation and stale visibility write-back.
                    NSApp.sendAction(#selector(NSSplitViewController.toggleSidebar(_:)), to: nil, from: nil)
                }
                .keyboardShortcut(WindowLayoutShortcut.leftSidebar)

                Button(layout.rightSidebarCollapsed ? "Show Right Sidebar" : "Hide Right Sidebar") {
                    layout.toggleRightSidebar()
                }
                .keyboardShortcut(WindowLayoutShortcut.rightSidebar)

                Button(layout.isTerminalDrawerOpen(for: store.mainSelection) ? "Hide Terminal" : "Show Terminal") {
                    layout.toggleTerminalDrawer(for: store.mainSelection)
                }
                .disabled(store.mainSelection == .none)
                .keyboardShortcut(WindowLayoutShortcut.terminalDrawer)

                Button("New Terminal") {
                    drawer.openNewTerminal(store: store, layout: layout)
                }
                .disabled(store.mainSelection == .none)
                .keyboardShortcut(WindowLayoutShortcut.newDrawerTerminal)

                Button("Next Terminal") {
                    drawerKey.map(drawer.selectNext(for:))
                }
                .disabled(!hasMultipleDrawerTerminals)
                .keyboardShortcut(WindowLayoutShortcut.nextDrawerTerminal)

                Button("Previous Terminal") {
                    drawerKey.map(drawer.selectPrevious(for:))
                }
                .disabled(!hasMultipleDrawerTerminals)
                .keyboardShortcut(WindowLayoutShortcut.previousDrawerTerminal)
            }
            .disabled(focusedStore == nil)
        }
    }

    private var drawerKey: TerminalDrawerKey? {
        TerminalDrawerKey(store.mainSelection)
    }

    private var hasMultipleDrawerTerminals: Bool {
        guard let drawerKey, layout.isTerminalDrawerOpen(for: store.mainSelection) else { return false }
        return drawer.tabs(for: drawerKey).items.count > 1
    }
}

/// Cmd+Æ uses the physical key that produces "æ" on a Danish keyboard.
public enum WindowLayoutShortcut {
    public static let leftSidebar = KeyboardShortcut("b", modifiers: [.command])
    public static let rightSidebar = KeyboardShortcut("b", modifiers: [.command, .option])
    public static let terminalDrawer = KeyboardShortcut("æ", modifiers: [.command])
    public static let newDrawerTerminal = KeyboardShortcut("t", modifiers: [.command])
    public static let nextDrawerTerminal = KeyboardShortcut(.tab, modifiers: [.control])
    public static let previousDrawerTerminal = KeyboardShortcut(.tab, modifiers: [.control, .shift])
}
