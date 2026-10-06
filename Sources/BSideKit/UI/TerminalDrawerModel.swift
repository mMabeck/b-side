import Foundation

@MainActor
final class TerminalDrawerModel: ObservableObject {
    static let shared = TerminalDrawerModel()

    @Published private(set) var tabsByKey: [TerminalDrawerKey: TerminalTabs<TerminalSurfaceHost>] = [:]

    private final class HostReference {
        weak var host: TerminalSurfaceHost?
    }

    func tabs(for key: TerminalDrawerKey) -> TerminalTabs<TerminalSurfaceHost> {
        tabsByKey[key] ?? TerminalTabs()
    }

    func ensureTerminal(for key: TerminalDrawerKey, directory: URL) {
        guard tabs(for: key).items.isEmpty else { return }
        addTerminal(for: key, directory: directory)
    }

    @discardableResult
    func addTerminal(for key: TerminalDrawerKey, directory: URL) -> TerminalSurfaceHost? {
        var tabs = tabs(for: key)
        guard tabs.canAdd else { return nil }
        let reference = HostReference()
        let host = TerminalSurfaceHost(workingDirectory: directory) { [weak self, reference] _ in
            Task { @MainActor in
                guard let host = reference.host else { return }
                self?.closeTerminal(host, for: key)
            }
        }
        reference.host = host
        tabs.add(host)
        tabsByKey[key] = tabs
        return host
    }

    func select(_ host: TerminalSurfaceHost, for key: TerminalDrawerKey) {
        update(key) { $0.select(host) }
    }

    func selectNext(for key: TerminalDrawerKey) { update(key) { $0.selectNext() } }
    func selectPrevious(for key: TerminalDrawerKey) { update(key) { $0.selectPrevious() } }

    /// Releasing the host ends its PTY; closing the last terminal collapses the drawer.
    func closeTerminal(_ host: TerminalSurfaceHost, for key: TerminalDrawerKey) {
        var tabs = tabs(for: key)
        tabs.close(host)
        tabsByKey[key] = tabs.items.isEmpty ? nil : tabs
        if tabs.items.isEmpty { WindowLayoutState.shared.setTerminalDrawer(key, open: false) }
    }

    func closeFocusedTerminal(for key: TerminalDrawerKey?) -> Bool {
        guard let key, WindowLayoutState.shared.openTerminalDrawers.contains(key),
              let host = tabs(for: key).selected, host.hasKeyboardFocus else { return false }
        closeTerminal(host, for: key)
        return true
    }

    func openNewTerminal(store: ProjectsStore, layout: WindowLayoutState) {
        guard let key = TerminalDrawerKey(store.mainSelection) else { return }
        addTerminal(for: key, directory: MainAreaView.resolvedDirectory(for: store))
        layout.setTerminalDrawer(key, open: true)
    }

    func purge(keeping keys: Set<TerminalDrawerKey>) {
        tabsByKey = tabsByKey.filter { keys.contains($0.key) }
    }

    private func update(_ key: TerminalDrawerKey, _ change: (inout TerminalTabs<TerminalSurfaceHost>) -> Void) {
        guard var tabs = tabsByKey[key] else { return }
        change(&tabs)
        tabsByKey[key] = tabs
    }
}

extension TerminalSurfaceHost: Identifiable {
    public nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
