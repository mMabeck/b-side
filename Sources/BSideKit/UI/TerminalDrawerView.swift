import Foundation
import SwiftUI

/// Hidden, not torn down, on selection change so running commands survive; `ContentView` keeps it mounted at zero height.
struct TerminalDrawerView: View {
    typealias DrawerKey = TerminalDrawerKey

    private struct DrawerState: Equatable {
        let key: DrawerKey?
        let isCollapsed: Bool
    }

    private struct SelectionState: Equatable {
        let key: DrawerKey?
        let selected: ObjectIdentifier?
    }

    var store: ProjectsStore
    var isCollapsed: Bool
    @ObservedObject var theme: GhosttyResolvedTheme = .shared
    @ObservedObject private var model: TerminalDrawerModel = .shared

    private var currentKey: DrawerKey? {
        DrawerKey(store.mainSelection)
    }

    private var currentTabs: TerminalTabs<TerminalSurfaceHost> {
        currentKey.map(model.tabs(for:)) ?? TerminalTabs()
    }

    private var liveKeys: Set<DrawerKey> {
        var keys = Set(store.tasksByProject.values.flatMap { $0.compactMap { $0.id.map(DrawerKey.task) } })
        keys.formUnion(store.projects.compactMap { $0.id.map(DrawerKey.project) })
        return keys
    }

    var body: some View {
        let tabs = currentTabs
        VStack(spacing: 0) {
            if tabs.items.count > 1, let key = currentKey {
                TerminalTabBar(tabs: tabs, theme: theme, model: model, key: key, add: { addTerminal(for: key) })
            }
            ZStack {
                ForEach(model.tabsByKey.keys.sorted { $0.rawValue < $1.rawValue }, id: \.self) { key in
                    let keyTabs = model.tabs(for: key)
                    ForEach(keyTabs.items) { host in
                        let isVisible = !isCollapsed && key == currentKey && host === keyTabs.selected
                        TerminalHostView(host: host)
                            .opacity(isVisible ? 1 : 0)
                            .allowsHitTesting(isVisible)
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if tabs.items.count == 1, let key = currentKey {
                    Button {
                        addTerminal(for: key)
                    } label: {
                        Image(systemName: "plus")
                            .font(.callout.weight(.medium))
                            .padding(4)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .padding(4)
                    .help("New Terminal (⌘T)")
                    .accessibilityLabel("New Terminal")
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 160, maxHeight: 240)
        .background(theme.palette.elevatedSurfaceBackground)
        .onChange(of: DrawerState(key: currentKey, isCollapsed: isCollapsed), initial: true) { old, new in
            if !new.isCollapsed { ensureTerminal(for: new.key) }
            syncVisibility()
            // Focus moves only on a toggle; switching to a task with an open drawer leaves focus in its main terminal.
            guard old.key == new.key, old.isCollapsed != new.isCollapsed, let key = new.key else { return }
            if new.isCollapsed {
                model.tabs(for: key).selected?.resignFocus()
                store.requestTerminalFocus()
            } else {
                model.tabs(for: key).selected?.focus()
            }
        }
        .onChange(of: model.tabsByKey) {
            syncVisibility()
        }
        .onChange(of: SelectionState(key: currentKey, selected: currentTabs.selected.map(ObjectIdentifier.init))) { old, new in
            guard !isCollapsed, old.key == new.key, new.selected != nil else { return }
            currentTabs.selected?.focus()
        }
        .onChange(of: liveKeys) { old, keys in
            model.purge(keeping: keys)
            WindowLayoutState.shared.forgetTerminalDrawers(old.subtracting(keys))
        }
    }

    private func directory() -> URL {
        MainAreaView.resolvedDirectory(for: store)
    }

    private func ensureTerminal(for key: DrawerKey?) {
        guard let key, store.mainSelection != .none else { return }
        model.ensureTerminal(for: key, directory: directory())
    }

    private func addTerminal(for key: DrawerKey) {
        model.addTerminal(for: key, directory: directory())
    }

    private func syncVisibility() {
        for (key, tabs) in model.tabsByKey {
            for host in tabs.items {
                host.isVisible = !isCollapsed && key == currentKey && host === tabs.selected
            }
        }
    }
}

private struct TerminalTabBar: View {
    let tabs: TerminalTabs<TerminalSurfaceHost>
    @ObservedObject var theme: GhosttyResolvedTheme
    let model: TerminalDrawerModel
    let key: TerminalDrawerKey
    let add: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(tabs.items.enumerated()), id: \.element.id) { index, host in
                TerminalTabItem(
                    host: host,
                    index: index,
                    isSelected: host === tabs.selected,
                    theme: theme,
                    select: { model.select(host, for: key) },
                    close: { model.closeTerminal(host, for: key) }
                )
            }
            Button {
                add()
            } label: {
                Image(systemName: "plus").font(.callout.weight(.medium))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .disabled(!tabs.canAdd)
            .help("New Terminal (⌘T)")
            .accessibilityLabel("New Terminal")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .frame(height: 24)
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme.palette.separator).frame(height: 1)
        }
    }
}

private struct TerminalTabItem: View {
    @ObservedObject var host: TerminalSurfaceHost
    let index: Int
    let isSelected: Bool
    let theme: GhosttyResolvedTheme
    let select: () -> Void
    let close: () -> Void
    @State private var isHovering = false

    private var label: String {
        host.title.isEmpty ? "\(index + 1)" : host.title
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: select) {
                Text(label)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 140, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Terminal \(index + 1), \(label)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 8, weight: .semibold))
            }
            .buttonStyle(.plain)
            .opacity(isSelected || isHovering ? 1 : 0)
            .accessibilityLabel("Close Terminal \(index + 1)")
        }
        .foregroundStyle(isSelected ? theme.palette.textPrimary : theme.palette.textSecondary)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(isSelected ? theme.palette.selectionBackground.opacity(0.35) : .clear)
        )
        .onHover { isHovering = $0 }
    }
}
