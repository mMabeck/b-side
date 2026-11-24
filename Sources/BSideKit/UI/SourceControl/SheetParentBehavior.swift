import AppKit
import SwiftUI

enum SheetParentSizing {
    static func size(parentContent: CGSize, margin: CGFloat, minimum: CGSize) -> CGSize {
        CGSize(
            width: max(minimum.width, parentContent.width - 2 * margin),
            height: max(minimum.height, parentContent.height - 2 * margin)
        )
    }

    /// Centred horizontally, `margin` below the parent's content top (where AppKit attaches sheets).
    @MainActor
    static func frame(in parent: NSWindow, margin: CGFloat, minimum: CGSize) -> NSRect {
        let content = parent.contentLayoutRect
        let size = size(parentContent: content.size, margin: margin, minimum: minimum)
        let top = parent.frame.minY + content.maxY - margin
        return NSRect(
            x: parent.frame.midX - size.width / 2,
            y: top - size.height,
            width: size.width,
            height: size.height
        )
    }
}

extension View {
    /// Keeps a sheet filling its parent window's content area (inset by `margin`), following parent resizes.
    func fillsSheetParent(margin: CGFloat, minimum: CGSize) -> some View {
        background(SheetParentSizer(margin: margin, minimum: minimum))
    }

    /// A click on the parent window's content (the sheet's "backdrop") calls `action` and is consumed.
    func dismissesOnBackdropClick(_ action: @escaping () -> Void) -> some View {
        background(BackdropClickMonitor(action: action))
    }
}

private struct SheetParentSizer: NSViewRepresentable {
    let margin: CGFloat
    let minimum: CGSize

    final class Coordinator {
        var observer: NSObjectProtocol?
        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WindowAccessor.View {
        let view = WindowAccessor.View(frame: .zero)
        view.configure = { [margin, minimum, coordinator = context.coordinator] window in
            MainActor.assumeIsolated { attach(window, coordinator, margin, minimum) }
        }
        return view
    }

    func updateNSView(_ nsView: WindowAccessor.View, context: Context) {
        nsView.configure = { [margin, minimum, coordinator = context.coordinator] window in
            MainActor.assumeIsolated { attach(window, coordinator, margin, minimum) }
        }
        nsView.scheduleConfigure()
    }

    static func dismantleNSView(_ nsView: WindowAccessor.View, coordinator: Coordinator) {
        if let observer = coordinator.observer { NotificationCenter.default.removeObserver(observer) }
        coordinator.observer = nil
    }

    @MainActor
    private func attach(_ window: NSWindow, _ coordinator: Coordinator, _ margin: CGFloat, _ minimum: CGSize) {
        guard let parent = window.sheetParent else { return }
        let apply: @MainActor @Sendable () -> Void = { [weak window, weak parent] in
            guard let window, let parent else { return }
            let frame = SheetParentSizing.frame(in: parent, margin: margin, minimum: minimum)
            if window.frame != frame { window.setFrame(frame, display: true) }
        }
        apply()
        guard coordinator.observer == nil else { return }
        coordinator.observer = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification, object: parent, queue: .main
        ) { _ in MainActor.assumeIsolated { apply() } }
    }
}

private struct BackdropClickMonitor: NSViewRepresentable {
    let action: () -> Void

    @MainActor
    final class Coordinator {
        var action: () -> Void
        var monitor: Any?
        init(action: @escaping () -> Void) { self.action = action }

        func install(for sheet: NSWindow) {
            guard monitor == nil, let parent = sheet.sheetParent else { return }
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self, weak parent] event in
                guard let self, let parent, event.window === parent,
                      parent.contentLayoutRect.contains(event.locationInWindow)
                else { return event }
                self.action()
                return nil
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeNSView(context: Context) -> WindowAccessor.View {
        let view = WindowAccessor.View(frame: .zero)
        view.configure = { [coordinator = context.coordinator] window in
            MainActor.assumeIsolated { coordinator.install(for: window) }
        }
        return view
    }

    func updateNSView(_ nsView: WindowAccessor.View, context: Context) {
        context.coordinator.action = action
    }

    static func dismantleNSView(_ nsView: WindowAccessor.View, coordinator: Coordinator) {
        MainActor.assumeIsolated { coordinator.remove() }
    }
}
