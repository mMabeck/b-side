import Foundation
import Testing

@testable import BSideKit

@MainActor
@Suite struct ChangesOverlayStoreTests {
    @Test func foldersStartExpandedAndCollapseSurvivesRefresh() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }
        let repo = try await TestRepo.makeRepo(in: root)
        try FileManager.default.createDirectory(at: repo.appendingPathComponent("src/ui"), withIntermediateDirectories: true)
        try "a\n".write(to: repo.appendingPathComponent("src/ui/a.swift"), atomically: true, encoding: .utf8)
        try "b\n".write(to: repo.appendingPathComponent("src/b.swift"), atomically: true, encoding: .utf8)

        let store = ChangesOverlayStore()
        store.present(task: TaskRecord(
            projectId: 1, name: "t", branchName: "main", branchCreatedByApp: false,
            worktreePath: repo.path, harness: "pi", permissionLevel: "default"
        ))
        defer { store.dismiss() }
        try await waitUntil { store.loadState == .loaded && !store.tree.isEmpty }
        #expect(store.collapsedFolderIDs.isEmpty)

        let expandedRowCount = store.visibleRows.count
        store.collapseAllFolders()
        let collapsed = store.collapsedFolderIDs
        #expect(!collapsed.isEmpty)
        #expect(store.visibleRows.count < expandedRowCount)

        await store.refresh()
        #expect(store.collapsedFolderIDs == collapsed)

        store.expandAllFolders()
        #expect(store.collapsedFolderIDs.isEmpty)

        store.collapseAllFolders()
        #expect(store.selectedPath == "src/ui/a.swift")
        store.selectNextFile()
        #expect(store.selectedPath == "src/b.swift")
        #expect(store.focusedRowID == "src/b.swift")
        #expect(store.collapsedFolderIDs == ["src/ui"])
        store.selectPreviousFile()
        #expect(store.selectedPath == "src/ui/a.swift")
        #expect(store.collapsedFolderIDs.isEmpty)
    }

    @Test func chosenBaseAndCommitStepsDriveTheComparison() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }
        let repo = try await TestRepo.makeRepo(in: root)
        let first = try await GitCLI.runText(["rev-parse", "HEAD"], in: repo).trimmingCharacters(in: .whitespacesAndNewlines)
        for name in ["a.txt", "b.txt"] {
            try "x\n".write(to: repo.appendingPathComponent(name), atomically: true, encoding: .utf8)
            _ = try await GitCLI.run(["add", "."], in: repo)
            _ = try await GitCLI.run(["commit", "-m", name], in: repo)
        }

        let store = ChangesOverlayStore()
        store.present(task: TaskRecord(
            projectId: 1, name: "t", branchName: "main", branchCreatedByApp: false,
            worktreePath: repo.path, harness: "pi", permissionLevel: "default", baseCommit: first
        ))
        defer { store.dismiss() }
        try await waitUntil { store.loadState == .loaded && store.files.count == 2 }
        #expect(store.taskBaseline == first)
        #expect(store.localRefs == ["main"])

        store.selectBase("HEAD")
        try await waitUntil { store.files.isEmpty && store.baseRefLabel == "HEAD" }
        #expect(store.canStepBaseOlder)

        store.stepBaseOlder()
        try await waitUntil { store.baseRefLabel == "HEAD~1" && store.files.count == 1 }
        store.stepBaseOlder()
        try await waitUntil { store.baseRefLabel == "HEAD~2" && store.files.count == 2 }
        #expect(!store.canStepBaseOlder)

        store.selectBase(nil)
        try await waitUntil { store.baseRefLabel == first }
        #expect(store.baseOffset == 0)
    }
}
