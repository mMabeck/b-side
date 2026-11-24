import SwiftUI

/// Icon-only button that always carries a tooltip, so no layout can ship an unlabelled icon.
struct ChangesIconButton: View {
    let help: String
    let systemImage: String
    var accessibilityLabel: String?
    let palette: BSidePalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .controlSize(.regular)
        .foregroundStyle(palette.textSecondary)
        .help(help)
        .accessibilityLabel(accessibilityLabel ?? help)
    }
}

struct ChangesFullFileToggle: View {
    let store: ChangesOverlayStore

    var body: some View {
        Toggle(isOn: Binding(get: { store.showsFullFile }, set: { store.setShowsFullFile($0) })) {
            Label("Full File", systemImage: "doc.plaintext")
                .labelStyle(.iconOnly)
                .font(.system(size: 14))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .toggleStyle(.button)
        .buttonStyle(.borderless)
        .controlSize(.regular)
        .help("Show the entire file, not just the changed lines")
    }
}

struct ChangesModePicker: View {
    let store: ChangesOverlayStore
    var width: CGFloat? = 300

    var body: some View {
        Picker("Mode", selection: Binding(get: { store.mode }, set: { store.setMode($0) })) {
            ForEach(ChangesOverlayStore.Mode.allCases) { mode in
                Text(mode.label).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.regular)
        .frame(width: width)
        .help("Which changes to show: All (since the base, including uncommitted), Committed (commits only) or Uncommitted (working tree vs HEAD)")
    }
}

struct ChangesLayoutPicker: View {
    @AppStorage(ChangesOverlayLayout.storageKey) private var layout = ChangesOverlayLayout.classic.rawValue

    var body: some View {
        Picker("Overlay layout", selection: $layout) {
            ForEach(ChangesOverlayLayout.allCases) { layout in
                Text(layout.label).tag(layout.rawValue)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
        .help("Overlay layout")
    }
}

struct ChangesStatsSummary: View {
    let store: ChangesOverlayStore
    let palette: BSidePalette

    var body: some View {
        let count = store.files.count
        let fileCount = "\(count) file\(count == 1 ? "" : "s")"
        HStack(spacing: 6) {
            Text("+\(store.totalAdded)").foregroundStyle(palette.statusSuccess)
            Text("\u{2212}\(store.totalRemoved)").foregroundStyle(palette.statusError)
            Text(fileCount).font(.callout)
        }
        .font(.callout.monospacedDigit())
        .help("\(store.totalAdded) lines added, \(store.totalRemoved) removed across \(fileCount)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(fileCount), \(store.totalAdded) additions, \(store.totalRemoved) deletions")
    }
}

/// "vs <base> ⌄ ↑ ↓": the compare-against menu with commit stepping.
struct ChangesBaseCompareMenu: View {
    let store: ChangesOverlayStore
    let palette: BSidePalette

    var body: some View {
        HStack(spacing: 4) {
            Text("vs")
                .font(.callout)
            Menu(store.baseRefLabel.map(Self.shortRef) ?? "No base") {
                let baseline = store.taskBaseline
                Button("\(baseline.map(Self.shortRef) ?? "Task start") (task base)") { store.selectBase(nil) }
                    .disabled(baseline == nil)
                Button("HEAD") { store.selectBase("HEAD") }
                if !store.localRefs.isEmpty {
                    Section("Local branches") {
                        ForEach(store.localRefs, id: \.self) { ref in
                            Button(ref) { store.selectBase(ref) }
                        }
                    }
                }
                if !store.remoteRefs.isEmpty {
                    Section("Remote branches") {
                        ForEach(store.remoteRefs, id: \.self) { ref in
                            Button(ref) { store.selectBase(ref) }
                        }
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(store.mode == .uncommitted)
            .help(store.mode == .uncommitted
                ? "Uncommitted changes are always compared against HEAD"
                : "Choose what to compare against: the task's starting point, HEAD or a branch")
            .accessibilityLabel("Compare against")
            ChangesIconButton(
                help: "Compare against a newer commit", systemImage: "chevron.up",
                accessibilityLabel: "Newer base commit", palette: palette
            ) { store.stepBaseNewer() }
            .disabled(store.mode == .uncommitted || store.baseOffset == 0)
            ChangesIconButton(
                help: "Compare against the previous commit", systemImage: "chevron.down",
                accessibilityLabel: "Older base commit", palette: palette
            ) { store.stepBaseOlder() }
            .disabled(store.mode == .uncommitted || !store.canStepBaseOlder)
        }
        .controlSize(.regular)
    }

    static func shortRef(_ ref: String) -> String {
        guard ref.count > 7, ref.range(of: "^[0-9a-f]{7,40}$", options: .regularExpression) != nil else {
            return ref
        }
        return String(ref.prefix(7))
    }
}

/// "3 of 12" with previous/next buttons; renders nothing while the file has no changes.
struct ChangesChangeNavigation: View {
    let store: ChangesOverlayStore
    let palette: BSidePalette

    var body: some View {
        if store.changeCount > 0 {
            Text(counterText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(palette.textSecondary)
                .accessibilityLabel(counterText)
            HStack(spacing: 2) {
                ChangesIconButton(
                    help: "Previous change (\u{21E7}F7, \u{2325}\u{2191})", systemImage: "chevron.up",
                    accessibilityLabel: "Previous Change", palette: palette
                ) { store.goToPreviousChange() }
                ChangesIconButton(
                    help: "Next change (F7, \u{2325}\u{2193})", systemImage: "chevron.down",
                    accessibilityLabel: "Next Change", palette: palette
                ) { store.goToNextChange() }
            }
            Divider().frame(height: 14)
        }
    }

    private var counterText: String {
        let count = store.changeCount
        guard let index = store.currentChangeIndex else { return "\(count) change\(count == 1 ? "" : "s")" }
        return "\(index + 1) of \(count)"
    }
}

/// The diff body for the selected file, including its loading, binary and error states.
struct ChangesDiffContentView: View {
    let store: ChangesOverlayStore
    let palette: BSidePalette

    var body: some View {
        if let diffErrorMessage = store.diffErrorMessage {
            SheetCenteredMessage(message: "Couldn't load diff: \(diffErrorMessage)", palette: palette)
        } else if let diffText = store.diffText {
            if diffText.isBinary {
                SheetCenteredMessage(message: "Binary file \u{2014} no text diff", palette: palette)
            } else if diffText.text.isEmpty {
                SheetCenteredMessage(message: "No changes", palette: palette)
            } else if let selectedPath = store.selectedPath {
                VStack(spacing: 0) {
                    if diffText.isTruncated {
                        SheetTruncationBanner(palette: palette)
                    }
                    DiffPaneView(
                        diffText: diffText.text, rows: store.diffRows, filePath: selectedPath, palette: palette,
                        focusedBlock: store.currentChangeBlock
                    )
                }
            }
        } else {
            SheetCenteredMessage(message: "Loading diff\u{2026}", palette: palette)
        }
    }
}

/// The change-kind letter (M, A, D, R, …), shared by the overlay tree and the sidebar list.
struct ChangesStatusBadge: View {
    let kind: GitCLI.FileChange.Kind
    let palette: BSidePalette

    var body: some View {
        Text(SourceControlRowView.badgeLetter(kind))
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(ChangesRowStyle.statusColor(kind, palette: palette))
            .frame(width: 12, alignment: .trailing)
            .help(SourceControlRowView.kindDescription(kind))
    }
}

/// "+12 −3" (or "bin"), shared by file rows, folder rows and the sidebar.
struct ChangesLineCounts: View {
    let added: Int?
    let removed: Int?
    var isBinary = false
    let palette: BSidePalette

    var body: some View {
        if isBinary {
            Text("bin")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(palette.textDisabled)
                .help("Binary file")
        } else {
            HStack(spacing: 3) {
                if let added, added > 0 {
                    Text("+\(added)").foregroundStyle(palette.statusSuccess)
                }
                if let removed, removed > 0 {
                    Text("\u{2212}\(removed)").foregroundStyle(palette.statusError)
                }
            }
            .font(.system(size: 10, design: .monospaced))
            .opacity(0.8)
        }
    }
}

struct ChangesFileNameText: View {
    let name: String
    let kind: GitCLI.FileChange.Kind
    let palette: BSidePalette

    var body: some View {
        Text(name)
            .font(.callout)
            .strikethrough(kind == .deleted)
            .foregroundStyle(ChangesRowStyle.statusColor(kind, palette: palette))
            .lineLimit(1)
            .truncationMode(.middle)
    }
}
