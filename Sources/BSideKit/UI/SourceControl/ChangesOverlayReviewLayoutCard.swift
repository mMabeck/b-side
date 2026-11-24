import SwiftUI

enum ReviewCardStyle {
    static let headerHeight: CGFloat = 40
    static let radius: CGFloat = 10
}

struct ReviewCardHeader: View {
    let file: ChangesTreeFile
    let palette: BSidePalette
    let isCollapsed: Bool
    @Binding var isViewed: Bool
    let toggleCollapsed: () -> Void
    let openInEditor: (() -> Void)?
    let openDiffInVSCode: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Button(action: toggleCollapsed) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(palette.textSecondary)
            .help(isCollapsed ? "Expand this file's diff" : "Collapse this file's diff")
            .accessibilityLabel(isCollapsed ? "Expand diff" : "Collapse diff")

            FileTypeIcon(kind: .file(path: file.path))
            pathLabel
            kindBadge
            Spacer(minLength: 8)
            counts
            if let openDiffInVSCode {
                iconButton("Open Diff in VS Code", systemImage: "rectangle.split.2x1", action: openDiffInVSCode)
            }
            if let openInEditor {
                iconButton("Open in Editor", systemImage: "square.and.pencil", action: openInEditor)
            }
            Toggle("Viewed", isOn: $isViewed)
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .foregroundStyle(palette.textSecondary)
                .help(isViewed ? "Mark as not viewed" : "Mark as viewed and collapse")
        }
        .padding(.horizontal, 10)
        .frame(height: ReviewCardStyle.headerHeight)
        .background(headerShape.fill(palette.elevatedSurfaceBackground))
        .overlay(headerShape.stroke(palette.separator, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private var headerShape: UnevenRoundedRectangle {
        let bottom = isCollapsed ? ReviewCardStyle.radius : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: ReviewCardStyle.radius, bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom, topTrailingRadius: ReviewCardStyle.radius)
    }

    private var pathLabel: some View {
        let directory = (file.path as NSString).deletingLastPathComponent
        return HStack(spacing: 0) {
            if !directory.isEmpty {
                Text(directory + "/")
                    .foregroundStyle(palette.textDisabled)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Text((file.path as NSString).lastPathComponent)
                .fontWeight(.semibold)
                .strikethrough(file.kind == .deleted)
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)
                .layoutPriority(1)
            if let origPath = file.origPath {
                Text("  \u{2190} \((origPath as NSString).lastPathComponent)")
                    .foregroundStyle(palette.textDisabled)
                    .lineLimit(1)
            }
        }
        .font(.callout)
        .help(file.path)
    }

    private var kindBadge: some View {
        let color = ChangesRowStyle.statusColor(file.kind, palette: palette)
        return Text(SourceControlRowView.kindDescription(file.kind))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
            .fixedSize()
    }

    @ViewBuilder
    private var counts: some View {
        if file.isBinary {
            Text("binary")
                .font(.caption.monospaced())
                .foregroundStyle(palette.textDisabled)
        } else {
            HStack(spacing: 5) {
                if let added = file.linesAdded, added > 0 {
                    Text("+\(added)").foregroundStyle(palette.statusSuccess)
                }
                if let removed = file.linesRemoved, removed > 0 {
                    Text("\u{2212}\(removed)").foregroundStyle(palette.statusError)
                }
            }
            .font(.caption.monospacedDigit())
            .fixedSize()
        }
    }

    private func iconButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(palette.textSecondary)
        .help(title)
        .accessibilityLabel(title)
    }
}

struct ReviewCardBody: View {
    let file: ChangesTreeFile
    let state: ReviewDiffState?
    let palette: BSidePalette
    let isRevealed: Bool
    let reveal: () -> Void

    static let largeChangeLines = 1500

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .background(bodyShape.fill(palette.windowBackground))
            .clipShape(bodyShape)
            .overlay(bodyShape.stroke(palette.separator, lineWidth: 1))
    }

    private var bodyShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 0, bottomLeadingRadius: ReviewCardStyle.radius,
            bottomTrailingRadius: ReviewCardStyle.radius, topTrailingRadius: 0)
    }

    private var changedLines: Int { (file.linesAdded ?? 0) + (file.linesRemoved ?? 0) }

    @ViewBuilder
    private var content: some View {
        if file.isBinary {
            message("Binary file \u{2014} no text diff")
        } else if !isRevealed, file.kind == .deleted {
            message("File deleted \u{2014} \(file.linesRemoved ?? 0) lines removed", action: "Show Diff")
        } else if !isRevealed, changedLines > Self.largeChangeLines {
            message("Large diff \u{2014} \(changedLines) changed lines", action: "Load Diff")
        } else {
            switch state {
            case nil:
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .accessibilityLabel("Loading diff")
            case .failed(let error):
                message("Couldn't load diff: \(error)")
            case .loaded(let diff):
                loaded(diff)
            }
        }
    }

    @ViewBuilder
    private func loaded(_ diff: ReviewDiff) -> some View {
        if diff.text.isBinary {
            message("Binary file \u{2014} no text diff")
        } else if diff.rows.isEmpty {
            message(file.kind == .renamed ? "Renamed without content changes" : "No changes")
        } else {
            VStack(spacing: 0) {
                if diff.text.isTruncated { SheetTruncationBanner(palette: palette) }
                DiffPaneView(diffText: diff.text.text, rows: diff.rows, filePath: file.path, palette: palette)
                    .frame(height: diff.height)
            }
        }
    }

    private func message(_ text: String, action: String? = nil) -> some View {
        HStack(spacing: 12) {
            Text(text)
                .font(.callout)
                .foregroundStyle(palette.textSecondary)
            if let action {
                Button(action, action: reveal)
                    .controlSize(.small)
                    .help("\(action) for \(file.path)")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56)
    }
}
