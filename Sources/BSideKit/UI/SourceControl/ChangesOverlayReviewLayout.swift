import SwiftUI

/// Pull-request style review: every changed file's diff stacked in one scrolling column.
struct ChangesOverlayReviewLayout: View {
    let context: ChangesOverlayContext

    @State private var loader = ReviewDiffLoader()
    @State private var tracker = ReviewScrollTracker()
    @State private var collapsed: Set<String> = []
    @State private var viewed: Set<String> = []
    @State private var revealed: Set<String> = []
    @State private var showsSidebar = true
    @State private var scrollTarget: ScrollTarget?

    private struct ScrollTarget: Equatable {
        let path: String
        let serial: Int
    }

    private var store: ChangesOverlayStore { context.store }
    private var palette: BSidePalette { context.palette }
    private var worktree: URL { URL(fileURLWithPath: context.task.worktreePath) }

    private var orderedFiles: [ChangesTreeFile] { store.tree.flatMap(\.leaves) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.windowBackground)
        .onChange(of: store.files, initial: true) { _, files in
            let paths = Set(files.map(\.path))
            collapsed.formIntersection(paths)
            viewed.formIntersection(paths)
            revealed.formIntersection(paths)
            loader.sync(store: store)
        }
        .onChange(of: store.mode) { loader.sync(store: store) }
        .onChange(of: store.comparisonBase) { loader.sync(store: store) }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Button { showsSidebar.toggle() } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 14))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help(showsSidebar ? "Hide File List" : "Show File List")
            .accessibilityLabel(showsSidebar ? "Hide file list" : "Show file list")

            VStack(alignment: .leading, spacing: 1) {
                Text(store.branchName ?? "Changes")
                    .font(.headline)
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !store.files.isEmpty { statsSummary }
            }
            baseControls
            Spacer(minLength: 12)
            Picker("Mode", selection: Binding(get: { store.mode }, set: { store.setMode($0) })) {
                ForEach(ChangesOverlayStore.Mode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 280)
            .help("Which changes to review")
            ChangesLayoutPicker()
            Button(action: context.close) {
                Image(systemName: "xmark")
                    .font(.system(size: 14))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(.cancelAction)
            .help("Close (Esc)")
            .accessibilityLabel("Close")
        }
        .foregroundStyle(palette.textSecondary)
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(palette.surfaceBackground)
        .accessibilityElement(children: .contain)
    }

    private var statsSummary: some View {
        let count = store.files.count
        return HStack(spacing: 5) {
            Text("+\(store.totalAdded)").foregroundStyle(palette.statusSuccess)
            Text("\u{2212}\(store.totalRemoved)").foregroundStyle(palette.statusError)
            Text("across \(count) file\(count == 1 ? "" : "s")").foregroundStyle(palette.textSecondary)
        }
        .font(.caption.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(store.totalAdded) additions, \(store.totalRemoved) deletions across \(count) files")
    }

    private var baseControls: some View {
        HStack(spacing: 2) {
            Text("vs").font(.callout)
            Menu(store.baseRefLabel.map(Self.shortRef) ?? "No base") {
                Button("\(store.taskBaseline.map(Self.shortRef) ?? "Task start") (task base)") { store.selectBase(nil) }
                    .disabled(store.taskBaseline == nil)
                Button("HEAD") { store.selectBase("HEAD") }
                if !store.localRefs.isEmpty {
                    Section("Local branches") {
                        ForEach(store.localRefs, id: \.self) { ref in Button(ref) { store.selectBase(ref) } }
                    }
                }
                if !store.remoteRefs.isEmpty {
                    Section("Remote branches") {
                        ForEach(store.remoteRefs, id: \.self) { ref in Button(ref) { store.selectBase(ref) } }
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(store.mode == .uncommitted)
            .help("Choose the base to compare against")
            .accessibilityLabel("Compare against")
            stepButton("Compare against a newer commit", "chevron.up", enabled: store.baseOffset > 0) { store.stepBaseNewer() }
            stepButton("Compare against the previous commit", "chevron.down", enabled: store.canStepBaseOlder) { store.stepBaseOlder() }
        }
    }

    private func stepButton(_ title: String, _ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(store.mode == .uncommitted || !enabled)
        .help(title)
        .accessibilityLabel(title)
    }

    private static func shortRef(_ ref: String) -> String {
        guard ref.count > 7, ref.range(of: "^[0-9a-f]{7,40}$", options: .regularExpression) != nil else { return ref }
        return String(ref.prefix(7))
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch store.loadState {
        case .idle:
            SheetCenteredMessage(message: "Loading\u{2026}", palette: palette)
        case .notARepository:
            SheetCenteredMessage(message: "This task's worktree is not inside a git repository.", palette: palette)
        case .error(let message):
            SheetCenteredMessage(message: "Couldn't load changes: \(message)", palette: palette)
        case .loaded:
            if store.files.isEmpty {
                if store.mode != .uncommitted, store.baseRefLabel == nil {
                    SheetCenteredMessage(message: "Couldn't determine this task's base commit", palette: palette)
                } else {
                    ContentUnavailableView(
                        "No Changes", systemImage: "checkmark.circle", description: Text("Nothing has changed for this mode."))
                        .foregroundStyle(palette.textSecondary)
                }
            } else {
                HStack(spacing: 0) {
                    if showsSidebar {
                        ReviewSidebar(
                            files: orderedFiles, selectedPath: store.selectedPath, viewed: viewed, palette: palette
                        ) { path in
                            store.select(path)
                            scroll(to: path)
                        }
                        .frame(width: 232)
                        Divider()
                    }
                    cards
                }
            }
        }
    }

    private var cards: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(orderedFiles) { file in
                        Section {
                            cardBody(file)
                        } header: {
                            cardHeader(file)
                                .id(file.path)
                                .padding(.horizontal, 20)
                                .background(palette.windowBackground)
                        }
                    }
                    Color.clear.frame(height: 320)
                }
                .padding(.top, 14)
            }
            .coordinateSpace(name: ReviewScrollTracker.space)
            .onChange(of: scrollTarget) { _, target in
                if let target { proxy.scrollTo(target.path, anchor: .top) }
            }
            .onChange(of: store.selectedPath) { _, path in
                guard let path, path != tracker.lastCommitted else { return }
                scroll(to: path)
            }
            .onAppear { tracker.onActive = { store.select($0) } }
        }
    }

    private func scroll(to path: String) {
        tracker.beginProgrammaticScroll(to: path)
        scrollTarget = ScrollTarget(path: path, serial: (scrollTarget?.serial ?? 0) + 1)
    }

    private func cardHeader(_ file: ChangesTreeFile) -> some View {
        ReviewCardHeader(
            file: file, palette: palette,
            isCollapsed: collapsed.contains(file.path), isViewed: viewedBinding(file.path),
            toggleCollapsed: { toggle(&collapsed, file.path) },
            openInEditor: context.openInEditor.map { open in { open(file.path) } },
            openDiffInVSCode: context.openDiffInVSCode.map { open in { open(file) } }
        )
    }

    private func viewedBinding(_ path: String) -> Binding<Bool> {
        Binding(
            get: { viewed.contains(path) },
            set: { isViewed in
                if isViewed { viewed.insert(path); collapsed.insert(path) }
                else { viewed.remove(path); collapsed.remove(path) }
            })
    }

    private func cardBody(_ file: ChangesTreeFile) -> some View {
        Group {
            if collapsed.contains(file.path) {
                Color.clear.frame(height: 14)
            } else {
                ReviewCardBody(
                    file: file, state: loader.states[file.path], palette: palette,
                    isRevealed: revealed.contains(file.path)
                ) { revealed.insert(file.path) }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 14)
                    .task(id: LoadKey(generation: loader.generation, revealed: revealed.contains(file.path))) {
                        guard shouldLoad(file) else { return }
                        await loader.load(file, worktree: worktree, palette: palette)
                    }
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(ReviewScrollTracker.space)) } action: { frame in
            tracker.report(file.path, frame: frame, order: orderedFiles.map(\.path))
        }
        .onDisappear { tracker.forget(file.path) }
    }

    private struct LoadKey: Equatable {
        let generation: Int
        let revealed: Bool
    }

    private func shouldLoad(_ file: ChangesTreeFile) -> Bool {
        if file.isBinary { return false }
        if revealed.contains(file.path) { return true }
        return file.kind != .deleted && (file.linesAdded ?? 0) + (file.linesRemoved ?? 0) <= ReviewCardBody.largeChangeLines
    }

    private func toggle(_ set: inout Set<String>, _ path: String) {
        if set.remove(path) == nil { set.insert(path) }
    }
}

/// Picks the file whose card sits under the pinned header and reports it once scrolling settles.
@MainActor
final class ReviewScrollTracker {
    nonisolated static let space = "reviewScroll"

    var onActive: ((String) -> Void)?
    private(set) var lastCommitted: String?
    private var frames: [String: CGRect] = [:]
    private var suppressedUntil = Date.distantPast
    private var pending: Task<Void, Never>?

    func beginProgrammaticScroll(to path: String) {
        lastCommitted = path
        suppressedUntil = Date().addingTimeInterval(0.8)
        pending?.cancel()
    }

    func forget(_ path: String) { frames[path] = nil }

    func report(_ path: String, frame: CGRect, order: [String]) {
        frames[path] = frame
        guard Date() >= suppressedUntil else { return }
        let line = ReviewCardStyle.headerHeight + 14
        let active = order.last { path in
            frames[path].map { $0.minY <= line && $0.maxY > line } ?? false
        }
        guard let active, active != lastCommitted else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let self else { return }
            lastCommitted = active
            onActive?(active)
        }
    }
}
