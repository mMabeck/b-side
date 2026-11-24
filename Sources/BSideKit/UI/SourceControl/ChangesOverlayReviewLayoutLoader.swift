import AppKit
import Observation

struct ReviewDiff: Equatable {
    let text: GitCLI.DiffText
    let rows: [UnifiedDiffRenderer.Row]
    let height: CGFloat
}

enum ReviewDiffState: Equatable {
    case loaded(ReviewDiff)
    case failed(String)
}

/// Loads each file's diff on demand, so a card only costs a git process once it scrolls into view.
@MainActor
@Observable
final class ReviewDiffLoader {
    private(set) var states: [String: ReviewDiffState] = [:]
    private(set) var generation = 0

    @ObservationIgnored private var requestedGeneration: [String: Int] = [:]
    @ObservationIgnored private var inputs: Inputs?

    private struct Inputs: Equatable {
        let mode: ChangesOverlayStore.Mode
        let base: String?
        let files: [ChangesTreeFile]
    }

    nonisolated static let maxBodyHeight: CGFloat = 1400
    nonisolated private static let bodyInsets: CGFloat = 16 + 10

    func sync(store: ChangesOverlayStore) {
        let new = Inputs(mode: store.mode, base: store.comparisonBase, files: store.files)
        guard new != inputs else { return }
        inputs = new
        generation += 1
        let paths = Set(new.files.map(\.path))
        states = states.filter { paths.contains($0.key) }
    }

    func load(_ file: ChangesTreeFile, worktree: URL, palette: BSidePalette) async {
        guard let inputs, requestedGeneration[file.path] != generation else { return }
        let current = generation
        requestedGeneration[file.path] = current
        do {
            let diff = try await Self.fetch(file, inputs: inputs, worktree: worktree)
            let (rows, height) = await Task.detached {
                let rows = diff.isBinary ? [] : UnifiedDiffRenderer.parse(diff.text)
                return (rows, Self.measuredHeight(rows, palette: palette))
            }.value
            guard current == generation else { return }
            states[file.path] = .loaded(ReviewDiff(text: diff, rows: rows, height: height))
        } catch {
            guard !Task.isCancelled else {
                requestedGeneration[file.path] = nil
                return
            }
            guard current == generation else { return }
            states[file.path] = .failed(String(describing: error))
        }
    }

    private static func fetch(_ file: ChangesTreeFile, inputs: Inputs, worktree: URL) async throws -> GitCLI.DiffText {
        if file.kind == .untracked {
            return try await GitCLI.diffForUntracked(file.path, at: worktree)
        }
        switch inputs.mode {
        case .all, .uncommitted:
            return try await GitCLI.workingTreeDiff(
                for: file.path, origPath: file.origPath, against: inputs.base ?? "HEAD", at: worktree)
        case .committed:
            guard let base = inputs.base else { return GitCLI.DiffText(text: "", isBinary: false, isTruncated: false) }
            return try await GitCLI.branchDiff(for: file.path, origPath: file.origPath, since: base, at: worktree)
        }
    }

    /// The diff view is an `NSScrollView`; sizing it to its content lets the outer column do the scrolling.
    nonisolated private static func measuredHeight(_ rows: [UnifiedDiffRenderer.Row], palette: BSidePalette) -> CGFloat {
        guard !rows.isEmpty else { return 0 }
        let text = UnifiedDiffRenderer.renderRows(rows, palette: palette).attributed
        let storage = NSTextStorage(attributedString: text)
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
        layout.addTextContainer(container)
        layout.ensureLayout(for: container)
        return min(ceil(layout.usedRect(for: container).height) + bodyInsets, maxBodyHeight)
    }
}
