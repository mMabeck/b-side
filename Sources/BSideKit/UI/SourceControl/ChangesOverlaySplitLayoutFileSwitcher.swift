import SwiftUI

struct SplitFileSwitcher: View {
    let files: [ChangesTreeFile]
    let selectedPath: String?
    let palette: BSidePalette
    let onSelect: (String) -> Void

    @State private var query = ""
    @State private var highlighted: String?
    @FocusState private var queryFocused: Bool

    private var matches: [ChangesTreeFile] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return files }
        return files.filter { file in
            let path = file.path.lowercased()
            return words.allSatisfy { path.contains($0) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Go to file…", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($queryFocused)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .onSubmit { if let path = highlighted ?? matches.first?.path { onSelect(path) } }
                .onKeyPress(.downArrow) { moveHighlight(1) }
                .onKeyPress(.upArrow) { moveHighlight(-1) }
                .accessibilityLabel("Filter changed files")
            Divider()
            if matches.isEmpty {
                Text("No matching files")
                    .font(.callout)
                    .foregroundStyle(palette.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(matches) { file in
                                row(file).id(file.path)
                            }
                        }
                        .padding(6)
                    }
                    .onChange(of: highlighted) { _, path in
                        if let path { proxy.scrollTo(path) }
                    }
                }
            }
        }
        .frame(width: 480, height: min(420, CGFloat(max(files.count, 3)) * 28 + 60))
        .background(palette.surfaceBackground)
        .onAppear {
            highlighted = selectedPath
            queryFocused = true
        }
        .onChange(of: query) { _, _ in highlighted = matches.first?.path }
    }

    private func moveHighlight(_ step: Int) -> KeyPress.Result {
        guard !matches.isEmpty else { return .handled }
        let index = highlighted.flatMap { path in matches.firstIndex { $0.path == path } } ?? (step > 0 ? -1 : matches.count)
        highlighted = matches[min(max(index + step, 0), matches.count - 1)].path
        return .handled
    }

    private func row(_ file: ChangesTreeFile) -> some View {
        let directory = (file.path as NSString).deletingLastPathComponent
        let isHighlighted = file.path == highlighted
        return Button { onSelect(file.path) } label: {
            HStack(spacing: 8) {
                FileTypeIcon(kind: .file(path: file.path))
                Text((file.path as NSString).lastPathComponent)
                    .font(.system(size: 12.5))
                    .strikethrough(file.kind == .deleted)
                    .foregroundStyle(ChangesRowStyle.statusColor(file.kind, palette: palette))
                    .lineLimit(1)
                if !directory.isEmpty {
                    Text(directory)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textDisabled)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Spacer(minLength: 8)
                if file.path == selectedPath {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.textSecondary)
                }
                if !file.isBinary {
                    HStack(spacing: 4) {
                        if let added = file.linesAdded, added > 0 { Text("+\(added)").foregroundStyle(palette.statusSuccess) }
                        if let removed = file.linesRemoved, removed > 0 { Text("\u{2212}\(removed)").foregroundStyle(palette.statusError) }
                    }
                    .font(.system(size: 10.5, design: .monospaced))
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isHighlighted ? palette.selectionBackground.opacity(0.55) : .clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(file.path), \(SourceControlRowView.kindDescription(file.kind).lowercased())")
    }
}
