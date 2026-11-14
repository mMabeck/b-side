import AppKit
import SwiftUI

/// SwiftUI drops `.help` on toolbar buttons on macOS 26, so tooltips are set on the
/// `NSToolbarItem`s directly, keyed by each item's current label.
struct ToolbarTooltips: NSViewRepresentable {
    let shortcuts: [String: KeyboardShortcut]

    final class View: NSView {
        var shortcuts: [String: KeyboardShortcut] = [:]
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observer.map(NotificationCenter.default.removeObserver)
            observer = nil
            guard let window else { return }
            // Labels change after SwiftUI updates (e.g. "Hide Sidebar" → "Show Sidebar"); every window update re-syncs.
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didUpdateNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.applyTooltips() }
            }
        }

        func applyTooltips() {
            for item in window?.toolbar?.items ?? [] {
                guard let shortcut = shortcuts[item.label] else { continue }
                let tooltip = "\(item.label) (\(KeyboardShortcutGlyph.symbols(for: shortcut)))"
                if item.toolTip != tooltip {
                    item.toolTip = tooltip
                }
            }
        }
    }

    func makeNSView(context: Context) -> View {
        let view = View(frame: .zero)
        view.shortcuts = shortcuts
        return view
    }

    func updateNSView(_ nsView: View, context: Context) {
        nsView.shortcuts = shortcuts
    }
}

extension View {
    func toolbarTooltips(_ shortcuts: [String: KeyboardShortcut]) -> some View {
        background(ToolbarTooltips(shortcuts: shortcuts))
    }
}
