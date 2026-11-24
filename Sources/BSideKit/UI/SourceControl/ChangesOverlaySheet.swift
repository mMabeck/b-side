import AppKit
import OSLog
import SwiftUI

/// Sheet shell: store lifecycle, window sizing, dismissal and keyboard navigation. The active layout draws everything inside.
struct ChangesOverlaySheet: View {
    let task: TaskRecord
    var onOpenInEditor: ((String) -> Void)?

    @State private var store: ChangesOverlayStore
    /// Fixed at presentation: the parent-following frame is owned by `fillsSheetParent`, so a later re-fit can't fight it.
    @State private var idealSize: CGSize
    @State private var vsCodePath: String?
    @AppStorage(ChangesOverlayLayout.storageKey) private var layoutRaw = ChangesOverlayLayout.classic.rawValue
    @ObservedObject private var theme: GhosttyResolvedTheme = .shared
    @Environment(\.dismiss) private var dismiss

    private let vsCodeDiffLauncher = VSCodeDiffLauncher()

    private static let minSize = CGSize(width: 1000, height: 600)
    private static let parentFraction: CGFloat = 0.86

    init(
        task: TaskRecord, parentContentSize: CGSize, store: ChangesOverlayStore = ChangesOverlayStore(),
        onOpenInEditor: ((String) -> Void)? = nil
    ) {
        self.task = task
        self.onOpenInEditor = onOpenInEditor
        _store = State(initialValue: store)
        _idealSize = State(initialValue: SheetParentSizing.size(
            parentContent: parentContentSize, fraction: Self.parentFraction, minimum: Self.minSize
        ))
    }

    private var context: ChangesOverlayContext {
        ChangesOverlayContext(
            store: store,
            palette: theme.palette,
            task: task,
            close: { dismiss() },
            openInEditor: onOpenInEditor,
            openDiffInVSCode: vsCodePath.map { codePath in { file in openDiffInVSCode(file: file, codePath: codePath) } }
        )
    }

    var body: some View {
        layoutContent
            .frame(
                minWidth: Self.minSize.width, idealWidth: idealSize.width,
                minHeight: Self.minSize.height, idealHeight: idealSize.height
            )
            .presentationSizing(.fitted)
            .themedWindow(theme.palette)
            .resizableSheetWindow()
            .fillsSheetParent(fraction: Self.parentFraction, minimum: Self.minSize)
            .dismissesOnBackdropClick { dismiss() }
            .onExitCommand { dismiss() }
            .closesSheetOnCommandW { dismiss() }
            .onAppear {
                store.present(task: task)
                vsCodePath = vsCodeDiffLauncher.resolveCodePath()
            }
            .onDisappear { store.dismiss() }
            .background(navigationShortcuts)
    }

    /// The one place that maps the layout setting to a view.
    @ViewBuilder
    private var layoutContent: some View {
        switch ChangesOverlayLayout(rawValue: layoutRaw) ?? .classic {
        case .classic:
            ChangesOverlayClassicLayout(context: context)
        case .review:
            ChangesOverlayClassicLayout(context: context)
        case .split:
            ChangesOverlayClassicLayout(context: context)
        }
    }

    // Hidden buttons keep the shortcuts live whether focus is in the tree or the diff text view.
    private var navigationShortcuts: some View {
        let f7 = KeyEquivalent(Character(UnicodeScalar(NSF7FunctionKey)!))
        return Group {
            Button("Next Change") { store.goToNextChange() }
                .keyboardShortcut(f7, modifiers: [])
            Button("Previous Change") { store.goToPreviousChange() }
                .keyboardShortcut(f7, modifiers: .shift)
            Button("Next Change") { store.goToNextChange() }
                .keyboardShortcut(.downArrow, modifiers: .option)
            Button("Previous Change") { store.goToPreviousChange() }
                .keyboardShortcut(.upArrow, modifiers: .option)
            Button("Next File") { store.selectNextFile() }
                .keyboardShortcut(.downArrow, modifiers: [.option, .command])
            Button("Previous File") { store.selectPreviousFile() }
                .keyboardShortcut(.upArrow, modifiers: [.option, .command])
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .frame(width: 0, height: 0)
    }


    // MARK: - Open Diff in VS Code

    private static let logger = Logger(subsystem: "dev.mabeck.bside", category: "changes-overlay")

    private func openDiffInVSCode(file: ChangesTreeFile, codePath: String) {
        guard let baseRefLabel = store.comparisonBase else { return }
        let worktreeURL = URL(fileURLWithPath: task.worktreePath)
        let fileName = (file.path as NSString).lastPathComponent
        let mode = store.mode
        Task {
            let baseContent: Data?
            if file.kind == .added || file.kind == .untracked {
                baseContent = nil
            } else {
                do {
                    baseContent = try await GitCLI.fileContent(file.origPath ?? file.path, at: baseRefLabel, in: worktreeURL)
                } catch {
                    Self.logger.error("Failed to load base content for \(file.path, privacy: .public) at \(baseRefLabel, privacy: .public): \(error, privacy: .public)")
                    return
                }
            }
            let currentContent: Data?
            switch VSCodeDiffLauncher.currentSideSource(mode: mode, kind: file.kind) {
            case .none:
                currentContent = nil
            case .worktreeFile:
                currentContent = try? Data(contentsOf: worktreeURL.appendingPathComponent(file.path))
            case .gitRef(let ref):
                currentContent = try? await GitCLI.fileContent(file.path, at: ref, in: worktreeURL)
            }
            try? vsCodeDiffLauncher.openDiff(fileName: fileName, baseContent: baseContent, currentContent: currentContent, codePath: codePath)
        }
    }
}

extension View {
    /// Grants `.resizable`, which SwiftUI sheets don't get by default.
    fileprivate func resizableSheetWindow() -> some View {
        background(WindowAccessor { window in
            if !window.styleMask.contains(.resizable) { window.styleMask.insert(.resizable) }
        })
    }
}
