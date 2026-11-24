import SwiftUI

struct ChangesOverlaySplitLayout: View {
    let context: ChangesOverlayContext

    @State private var showsFileSwitcher = false
    private var store: ChangesOverlayStore { context.store }
    private var palette: BSidePalette { context.palette }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.windowBackground)
        .background(navigationShortcuts)
    }

    // MARK: - Toolbar

    private var selectedFile: ChangesTreeFile? {
        store.selectedPath.flatMap { path in store.files.first { $0.path == path } }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            if !store.files.isEmpty {
                fileNavigation
                changeNavigation
            }
            Spacer(minLength: 8)
            modePicker
            baseMenu
            if selectedFile != nil { fileActions }
            iconButton("Close (Esc)", systemImage: "xmark", accessibilityLabel: "Close", action: context.close)
                .keyboardShortcut(.cancelAction)
        }
        .foregroundStyle(palette.textSecondary)
        .padding(.horizontal, 12)
        .frame(height: 44)
        .accessibilityElement(children: .contain)
    }

    private var fileNavigation: some View {
        HStack(spacing: 2) {
            iconButton("Previous File (\u{2325}\u{2318}\u{2191})", systemImage: "chevron.left", accessibilityLabel: "Previous File") {
                store.selectPreviousFile()
            }
            fileSwitcherButton
            iconButton("Next File (\u{2325}\u{2318}\u{2193})", systemImage: "chevron.right", accessibilityLabel: "Next File") {
                store.selectNextFile()
            }
        }
    }

    private var fileSwitcherButton: some View {
        Button { showsFileSwitcher.toggle() } label: {
            HStack(spacing: 8) {
                if let file = selectedFile {
                    let directory = (file.path as NSString).deletingLastPathComponent
                    FileTypeIcon(kind: .file(path: file.path))
                    Text((file.path as NSString).lastPathComponent)
                        .font(.system(size: 13, weight: .semibold))
                        .strikethrough(file.kind == .deleted)
                        .foregroundStyle(ChangesRowStyle.statusColor(file.kind, palette: palette))
                        .lineLimit(1)
                        .layoutPriority(2)
                    if !directory.isEmpty {
                        Text(directory)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textDisabled)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                    Text(fileCounterText)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(palette.textSecondary)
                        .layoutPriority(3)
                } else {
                    Text("Choose a file").font(.system(size: 13))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.textDisabled)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .frame(maxWidth: 440, alignment: .leading)
            .background(palette.surfaceBackground, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.separator))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Go to File (\u{2318}P)")
        .accessibilityLabel("Go to file, \(selectedFile?.path ?? "none selected"), \(fileCounterText)")
        .popover(isPresented: $showsFileSwitcher, arrowEdge: .bottom) {
            SplitFileSwitcher(files: store.files, selectedPath: store.selectedPath, palette: palette) { path in
                store.select(path)
                showsFileSwitcher = false
            }
        }
    }

    private var fileCounterText: String {
        guard let path = store.selectedPath, let index = store.files.firstIndex(where: { $0.path == path }) else { return "" }
        return "\(index + 1) of \(store.files.count)"
    }

    @ViewBuilder
    private var changeNavigation: some View {
        if store.changeCount > 0 {
            HStack(spacing: 2) {
                iconButton("Previous Change (\u{21E7}F7, \u{2325}\u{2191})", systemImage: "chevron.up", accessibilityLabel: "Previous Change") {
                    store.goToPreviousChange()
                }
                Text(changeCounterText)
                    .font(.system(size: 11).monospacedDigit())
                    .frame(minWidth: 52)
                    .accessibilityLabel(changeCounterText)
                iconButton("Next Change (F7, \u{2325}\u{2193})", systemImage: "chevron.down", accessibilityLabel: "Next Change") {
                    store.goToNextChange()
                }
            }
        }
    }

    private var changeCounterText: String {
        let count = store.changeCount
        guard let index = store.currentChangeIndex else { return "\(count) change\(count == 1 ? "" : "s")" }
        return "\(index + 1) of \(count)"
    }

    private var modePicker: some View {
        Picker("Mode", selection: Binding(get: { store.mode }, set: { store.setMode($0) })) {
            ForEach(ChangesOverlayStore.Mode.allCases) { mode in
                Text(mode.label).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 250)
        .help("Which changes to show: all, committed on the branch, or uncommitted")
    }

    private var baseMenu: some View {
        Menu {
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
            Divider()
            Button("Compare Against Newer Commit") { store.stepBaseNewer() }
                .disabled(store.baseOffset == 0)
            Button("Compare Against Previous Commit") { store.stepBaseOlder() }
                .disabled(!store.canStepBaseOlder)
        } label: {
            Text("vs \(store.baseRefLabel.map(Self.shortRef) ?? "No base")")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(store.mode == .uncommitted)
        .help("Choose what the changes are compared against")
        .accessibilityLabel("Compare against \(store.baseRefLabel ?? "no base")")
    }

    private var fileActions: some View {
        HStack(spacing: 2) {
            Toggle(isOn: Binding(get: { store.showsFullFile }, set: { store.setShowsFullFile($0) })) {
                Label("Full File", systemImage: "doc.plaintext")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 14))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .toggleStyle(.button)
            .buttonStyle(.borderless)
            .help("Show the entire file, not just the changed lines")
            if let file = selectedFile, let openDiffInVSCode = context.openDiffInVSCode {
                iconButton("Open Diff in VS Code", systemImage: "rectangle.split.2x1") { openDiffInVSCode(file) }
            }
            if let file = selectedFile, let openInEditor = context.openInEditor {
                iconButton("Open in Editor", systemImage: "square.and.pencil") { openInEditor(file.path) }
            }
        }
    }

    private func iconButton(
        _ help: String, systemImage: String, accessibilityLabel: String? = nil, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(palette.textSecondary)
        .help(help)
        .accessibilityLabel(accessibilityLabel ?? help)
    }

    private static func shortRef(_ ref: String) -> String {
        guard ref.count > 7, ref.range(of: "^[0-9a-f]{7,40}$", options: .regularExpression) != nil else { return ref }
        return String(ref.prefix(7))
    }

    private var navigationShortcuts: some View {
        let f7 = KeyEquivalent(Character(UnicodeScalar(NSF7FunctionKey)!))
        return Group {
            Button("Next Change") { store.goToNextChange() }.keyboardShortcut(f7, modifiers: [])
            Button("Previous Change") { store.goToPreviousChange() }.keyboardShortcut(f7, modifiers: .shift)
            Button("Next Change") { store.goToNextChange() }.keyboardShortcut(.downArrow, modifiers: .option)
            Button("Previous Change") { store.goToPreviousChange() }.keyboardShortcut(.upArrow, modifiers: .option)
            Button("Next File") { store.selectNextFile() }.keyboardShortcut(.downArrow, modifiers: [.option, .command])
            Button("Previous File") { store.selectPreviousFile() }.keyboardShortcut(.upArrow, modifiers: [.option, .command])
            Button("Go to File") { showsFileSwitcher.toggle() }.keyboardShortcut("p", modifiers: .command)
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .frame(width: 0, height: 0)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch store.loadState {
        case .idle:
            SheetCenteredMessage(message: "Loading…", palette: palette)
        case .notARepository:
            SheetCenteredMessage(message: "This task's worktree is not inside a git repository.", palette: palette)
        case .error(let message):
            SheetCenteredMessage(message: "Couldn't load changes: \(message)", palette: palette)
        case .loaded:
            if store.files.isEmpty {
                if store.mode != .uncommitted, store.baseRefLabel == nil {
                    SheetCenteredMessage(message: "Couldn't determine this task's base commit", palette: palette)
                } else {
                    ContentUnavailableView("No Changes", systemImage: "checkmark.circle", description: Text("Nothing has changed for this mode."))
                        .foregroundStyle(palette.textSecondary)
                }
            } else {
                diffContent
            }
        }
    }

    @ViewBuilder
    private var diffContent: some View {
        if let message = store.diffErrorMessage {
            SheetCenteredMessage(message: "Couldn't load diff: \(message)", palette: palette)
        } else if let diffText = store.diffText, let path = store.selectedPath {
            if diffText.isBinary {
                SheetCenteredMessage(message: "Binary file — no text diff", palette: palette)
            } else if diffText.text.isEmpty {
                SheetCenteredMessage(message: "No changes", palette: palette)
            } else {
                VStack(spacing: 0) {
                    if diffText.isTruncated { SheetTruncationBanner(palette: palette) }
                    columnHeaders
                    Divider()
                    SplitDiffPane(
                        diffText: diffText.text, rows: store.diffRows, filePath: path, palette: palette,
                        focusedBlock: store.currentChangeBlock
                    )
                }
            }
        } else {
            SheetCenteredMessage(message: "Loading diff…", palette: palette)
        }
    }

    private var columnHeaders: some View {
        HStack(spacing: 0) {
            columnHeader(store.mode == .uncommitted ? "HEAD" : (store.baseRefLabel.map(Self.shortRef) ?? "Base"), systemImage: "minus.circle.fill", tint: palette.statusError)
            Divider()
            columnHeader(store.mode == .committed ? "Branch" : "Working Tree", systemImage: "plus.circle.fill", tint: palette.statusSuccess)
            Color.clear.frame(width: SplitDiffMetrics.minimapWidth)
        }
        .frame(height: 24)
        .background(palette.surfaceBackground)
        .accessibilityHidden(true)
    }

    private func columnHeader(_ title: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage).font(.system(size: 10)).foregroundStyle(tint)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.textSecondary).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
    }
}

struct SplitDiffPane: View {
    let diffText: String
    let rows: [UnifiedDiffRenderer.Row]
    let filePath: String
    let palette: BSidePalette
    var focusedBlock: DiffChangeBlock?

    @State private var content: SplitDiffContent?

    private struct RenderKey: Equatable {
        let filePath: String
        let diffText: String
        let palette: BSidePalette
    }

    var body: some View {
        Group {
            if let content {
                SplitDiffRepresentable(content: content, palette: palette, focusedRows: focusedRows(in: content))
            } else {
                palette.windowBackground
            }
        }
        .task(id: RenderKey(filePath: filePath, diffText: diffText, palette: palette)) { await render() }
    }

    private func focusedRows(in content: SplitDiffContent) -> ClosedRange<Int>? {
        guard content.diffText == diffText, let focusedBlock else { return nil }
        return content.layout.rowRange(of: focusedBlock)
    }

    private func render() async {
        let plain = SplitDiffContentBuilder.plain(rows: rows, diffText: diffText, filePath: filePath, palette: palette)
        content = plain
        if let highlighted = await SplitDiffContentBuilder.highlighted(plain, filePath: filePath, palette: palette), !Task.isCancelled {
            content = highlighted
        }
    }
}
