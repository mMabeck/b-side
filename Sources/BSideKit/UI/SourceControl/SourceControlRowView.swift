import SwiftUI

struct SourceControlRowView: View {
    let row: SourceControlStore.Row
    let palette: BSidePalette
    var onStage: (() -> Void)?
    var onUnstage: (() -> Void)?
    var onDiscard: (() -> Void)?

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 6) {
            FileTypeIcon(kind: .file(path: row.path))
            ChangesFileNameText(name: row.displayName, kind: row.kind, palette: palette)

            Spacer(minLength: 4)

            if isHovering && (onStage != nil || onUnstage != nil || onDiscard != nil) {
                hoverButtons
            } else {
                ChangesLineCounts(added: row.linesAdded, removed: row.linesRemoved, isBinary: row.isBinary, palette: palette)
            }
            ChangesStatusBadge(kind: row.kind, palette: palette)
        }
        .frame(minHeight: ChangesRowStyle.rowHeight)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(Self.kindDescription(row.kind)), \(row.path)")
    }

    private var hoverButtons: some View {
        HStack(spacing: 4) {
            if let onStage {
                iconButton("plus", label: "Stage \(row.displayName)", help: "Stage this file", action: onStage)
            }
            if let onUnstage {
                iconButton("minus", label: "Unstage \(row.displayName)", help: "Unstage this file", action: onUnstage)
            }
            if let onDiscard {
                iconButton("arrow.uturn.backward", label: "Discard changes to \(row.displayName)", help: "Discard changes to this file", action: onDiscard)
            }
        }
    }

    private func iconButton(_ systemImage: String, label: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 16, height: 16)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(palette.textSecondary)
        .help(help)
        .accessibilityLabel(label)
    }

    static func badgeLetter(_ kind: GitCLI.FileChange.Kind) -> String {
        switch kind {
        case .added: return "A"
        case .modified: return "M"
        case .deleted: return "D"
        case .renamed: return "R"
        case .typeChanged: return "T"
        case .untracked: return "U"
        case .conflicted: return "C"
        }
    }

    static func kindDescription(_ kind: GitCLI.FileChange.Kind) -> String {
        switch kind {
        case .added: return "Added"
        case .modified: return "Modified"
        case .deleted: return "Deleted"
        case .renamed: return "Renamed"
        case .typeChanged: return "Type changed"
        case .untracked: return "Untracked"
        case .conflicted: return "Conflicted"
        }
    }
}
