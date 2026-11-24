import SwiftUI

struct ReviewFileGroup: Identifiable {
    let directory: String
    let files: [ChangesTreeFile]
    var id: String { directory + "\u{0}" + (files.first?.path ?? "") }

    static func groups(of files: [ChangesTreeFile]) -> [ReviewFileGroup] {
        var result: [ReviewFileGroup] = []
        for file in files {
            let directory = (file.path as NSString).deletingLastPathComponent
            if let last = result.last, last.directory == directory {
                result[result.count - 1] = ReviewFileGroup(directory: directory, files: last.files + [file])
            } else {
                result.append(ReviewFileGroup(directory: directory, files: [file]))
            }
        }
        return result
    }
}

struct ReviewSidebar: View {
    let files: [ChangesTreeFile]
    let selectedPath: String?
    let viewed: Set<String>
    let palette: BSidePalette
    let select: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(ReviewFileGroup.groups(of: files)) { group in
                            groupHeader(group.directory)
                            ForEach(group.files) { file in
                                row(file)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 8)
                }
                .onChange(of: selectedPath) { _, path in
                    if let path { proxy.scrollTo(path) }
                }
            }
        }
        .background(palette.surfaceBackground)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Changed files")
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Files")
                .font(.callout.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
            Spacer()
            Text("\(viewed.count) of \(files.count) viewed")
                .font(.caption.monospacedDigit())
                .foregroundStyle(palette.textSecondary)
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
    }

    private func groupHeader(_ directory: String) -> some View {
        Text(directory.isEmpty ? "Top level" : directory)
            .font(.caption.weight(.medium))
            .foregroundStyle(palette.textDisabled)
            .lineLimit(1)
            .truncationMode(.head)
            .padding(.horizontal, 8)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ file: ChangesTreeFile) -> some View {
        let isSelected = file.path == selectedPath
        let isViewed = viewed.contains(file.path)
        let status = ChangesRowStyle.statusColor(file.kind, palette: palette)
        return Button { select(file.path) } label: {
            HStack(spacing: 6) {
                FileTypeIcon(kind: .file(path: file.path))
                Text((file.path as NSString).lastPathComponent)
                    .font(.callout)
                    .strikethrough(file.kind == .deleted)
                    .foregroundStyle(isSelected ? palette.selectionForeground : palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                if isViewed {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.selectionForeground : palette.textDisabled)
                } else {
                    Circle()
                        .fill(isSelected ? palette.selectionForeground : status)
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 26)
            .opacity(isViewed && !isSelected ? 0.6 : 1)
            .background(
                RoundedRectangle(cornerRadius: 6).fill(isSelected ? palette.selectionBackground : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(file.path)
        .help("Scroll to \(file.path)")
        .accessibilityLabel(
            "\(file.path), \(SourceControlRowView.kindDescription(file.kind).lowercased())\(isViewed ? ", viewed" : "")"
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
