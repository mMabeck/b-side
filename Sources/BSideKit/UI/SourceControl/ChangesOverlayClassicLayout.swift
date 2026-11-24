import AppKit
import SwiftUI

/// Header on top, file tree on the left, diff on the right.
struct ChangesOverlayClassicLayout: View {
    let context: ChangesOverlayContext

    @State private var treeWidth: CGFloat = 240
    @State private var treeWidthDragStart: CGFloat?
    @State private var isHoveringDivider = false
    @State private var resizeCursorPushed = false

    private static let treeWidthRange: ClosedRange<CGFloat> = 200...360
    private static let paneHeaderHeight: CGFloat = 36

    private var store: ChangesOverlayStore { context.store }
    private var palette: BSidePalette { context.palette }

    private var selectionBinding: Binding<String?> {
        Binding(get: { store.focusedRowID }, set: { store.focusRow($0) })
    }

    var body: some View {
        VStack(spacing: 0) {
            infoBar
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Header

    private var infoBar: some View {
        HStack(spacing: 12) {
            if let branchName = store.branchName {
                Text(branchName)
                    .font(.headline)
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            ChangesBaseCompareMenu(store: store, palette: palette)
            Spacer(minLength: 12)
            if !store.files.isEmpty { ChangesStatsSummary(store: store, palette: palette) }
            ChangesLayoutPicker()
            ChangesModePicker(store: store)
            ChangesIconButton(help: "Close (Esc)", systemImage: "xmark", accessibilityLabel: "Close", palette: palette) {
                context.close()
            }
            .keyboardShortcut(.cancelAction)
        }
        .foregroundStyle(palette.textSecondary)
        .padding(.horizontal, 16)
        .frame(height: 48)
        .accessibilityElement(children: .contain)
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
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    emptyState
                }
            } else {
                HStack(spacing: 0) {
                    treeList
                        .frame(width: treeWidth)
                    treeWidthDivider
                    diffPane
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "No Changes",
            systemImage: "checkmark.circle",
            description: Text("Nothing has changed for this mode.")
        )
        .foregroundStyle(palette.textSecondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Tree

    private var treeList: some View {
        VStack(spacing: 0) {
            treeHeader
            Divider()
            ScrollViewReader { proxy in
                List(selection: selectionBinding) {
                    ForEach(store.visibleRows) { row in
                        treeRow(row)
                            .listRowInsets(EdgeInsets(top: 0, leading: 8 + CGFloat(row.depth) * 12, bottom: 0, trailing: 10))
                            .listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
                .environment(\.defaultMinListRowHeight, ChangesRowStyle.rowHeight)
                .scrollContentBackground(.hidden)
                .onKeyPress(.leftArrow) { handleTreeKey { store.collapseFocusedOrMoveToParent() } }
                .onKeyPress(.rightArrow) { handleTreeKey { store.expandFocusedOrMoveToFirstChild() } }
                .onKeyPress(.space) { handleTreeKey(foldersOnly: true) { store.toggleFocusedFolder() } }
                .onKeyPress(.return) { handleTreeKey(foldersOnly: true) { store.toggleFocusedFolder() } }
                .onChange(of: store.focusedRowID) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
        }
        .background(palette.surfaceBackground)
    }

    @ViewBuilder
    private func treeRow(_ row: ChangesTreeRow) -> some View {
        switch row.node {
        case .file(let file):
            ChangesFileRow(file: file, palette: palette)
                .tag(file.id)
        case .folder(let folder):
            ChangesFolderRow(
                folder: folder,
                isExpanded: !store.collapsedFolderIDs.contains(folder.id),
                palette: palette
            ) {
                store.focusRow(folder.id)
                store.toggleFolder(folder.id)
            }
            .tag(folder.id)
        }
    }

    private func handleTreeKey(foldersOnly: Bool = false, _ action: () -> Void) -> KeyPress.Result {
        guard let id = store.focusedRowID else { return .ignored }
        let isFile = store.files.contains { $0.path == id }
        if isFile && foldersOnly { return .ignored }
        action()
        return .handled
    }

    private var treeHeader: some View {
        HStack(spacing: 6) {
            Text("Changes")
                .font(.callout.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
            Text("\(store.files.count)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(palette.textSecondary)
                .accessibilityLabel("\(store.files.count) changed files")
            Spacer()
            HStack(spacing: 2) {
                ChangesIconButton(help: "Expand all folders", systemImage: "arrow.up.left.and.arrow.down.right", accessibilityLabel: "Expand All", palette: palette) {
                    store.expandAllFolders()
                }
                ChangesIconButton(help: "Collapse all folders", systemImage: "arrow.down.right.and.arrow.up.left", accessibilityLabel: "Collapse All", palette: palette) {
                    store.collapseAllFolders()
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.paneHeaderHeight)
    }

    /// 1pt line with a wider drag hit area, not `HSplitView` (`updateConstraints` crash); global coordinates keep the drag in sync.
    private var treeWidthDivider: some View {
        palette.separator
            .frame(width: 1)
            .overlay { dividerHitArea }
    }

    private var dividerHitArea: some View {
        Color.clear
            .frame(width: 8)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHoveringDivider = hovering
                syncResizeCursor()
            }
            .onDisappear {
                isHoveringDivider = false
                treeWidthDragStart = nil
                syncResizeCursor()
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let startWidth = treeWidthDragStart ?? treeWidth
                        treeWidthDragStart = startWidth
                        treeWidth = min(max(startWidth + value.translation.width, Self.treeWidthRange.lowerBound), Self.treeWidthRange.upperBound)
                    }
                    .onEnded { _ in
                        treeWidthDragStart = nil
                        syncResizeCursor()
                    }
            )
    }

    // Hover and drag both keep the cursor; tracking our own push keeps the stack balanced.
    private func syncResizeCursor() {
        let wanted = isHoveringDivider || treeWidthDragStart != nil
        guard wanted != resizeCursorPushed else { return }
        if wanted { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
        resizeCursorPushed = wanted
    }

    // MARK: - Diff pane

    @ViewBuilder
    private var diffPane: some View {
        if let selectedPath = store.selectedPath, let file = store.files.first(where: { $0.path == selectedPath }) {
            VStack(alignment: .leading, spacing: 0) {
                diffHeader(for: file)
                Divider()
                ChangesDiffContentView(store: store, palette: palette)
            }
        } else {
            SheetCenteredMessage(message: "Select a file to see its diff.", palette: palette)
        }
    }

    private func diffHeader(for file: ChangesTreeFile) -> some View {
        let directory = (file.path as NSString).deletingLastPathComponent
        return HStack(spacing: 8) {
            FileTypeIcon(kind: .file(path: file.path))
            Text((file.path as NSString).lastPathComponent)
                .font(.callout.weight(.semibold))
                .strikethrough(file.kind == .deleted)
                .foregroundStyle(ChangesRowStyle.statusColor(file.kind, palette: palette))
                .lineLimit(1)
            if !directory.isEmpty {
                Text(directory)
                    .font(.caption)
                    .foregroundStyle(palette.textDisabled)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Text(SourceControlRowView.kindDescription(file.kind))
                .font(.caption)
                .foregroundStyle(palette.textSecondary)
                .layoutPriority(1)
            Spacer(minLength: 8)
            ChangesChangeNavigation(store: store, palette: palette)
            HStack(spacing: 2) {
                ChangesFullFileToggle(store: store)
                if let openDiffInVSCode = context.openDiffInVSCode {
                    ChangesIconButton(help: "Open this diff in VS Code", systemImage: "rectangle.split.2x1", accessibilityLabel: "Open Diff in VS Code", palette: palette) {
                        openDiffInVSCode(file)
                    }
                }
                if let openInEditor = context.openInEditor {
                    ChangesIconButton(help: "Open this file in your editor", systemImage: "square.and.pencil", accessibilityLabel: "Open in Editor", palette: palette) {
                        openInEditor(file.path)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.paneHeaderHeight)
        .background(palette.surfaceBackground)
        .accessibilityElement(children: .contain)
    }
}
