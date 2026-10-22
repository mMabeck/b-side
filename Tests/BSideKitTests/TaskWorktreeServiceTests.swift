import Foundation
import Testing

@testable import BSideKit

@Suite("TaskWorktreeService")
struct TaskWorktreeServiceTests {
    @Test("createWorktree creates a branch named from the task and a worktree checked out on it")
    func createsBranchAndWorktree() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Fix the thing",
            baseRef: "main"
        )

        #expect(result.branchName == "task/fix-the-thing")
        #expect(result.branchCreatedByApp == true)
        #expect(result.worktreePath == "\(repoURL.path)-worktrees/fix-the-thing")
        #expect(FileManager.default.fileExists(atPath: result.worktreePath))
        #expect(FileManager.default.fileExists(atPath: "\(result.worktreePath)/README.md"))

        let currentBranch = await GitCLI.currentBranch(at: URL(fileURLWithPath: result.worktreePath))
        #expect(currentBranch == "task/fix-the-thing")
    }

    @Test("createWorktree with useWorktree disabled runs the task in the project's own checkout")
    func runsInPlaceWhenWorktreeDisabled() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "In place task",
            baseRef: "main",
            useWorktree: false
        )

        #expect(result.worktreePath == project.path)
        #expect(result.branchCreatedByApp == false)
        #expect(result.branchName == "main")
    }

    @Test("repeated blank-name tasks get distinct worktree paths")
    func distinctSlugsForRepeatedNames() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let first = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "New Task",
            baseRef: "main"
        )
        let second = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "New Task",
            baseRef: "main"
        )

        #expect(first.worktreePath == "\(repoURL.path)-worktrees/new-task")
        #expect(second.worktreePath == "\(repoURL.path)-worktrees/new-task-2")
        #expect(first.branchName == "task/new-task")
        #expect(second.branchName == "task/new-task-2")
        #expect(FileManager.default.fileExists(atPath: second.worktreePath))
    }

    @Test("baseSlugOverride names the worktree/branch instead of the task name")
    func baseSlugOverrideNamesWorktreeAndBranch() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "New Task",
            baseRef: "main",
            baseSlugOverride: "new-task-abcd"
        )

        #expect(result.worktreePath == "\(repoURL.path)-worktrees/new-task-abcd")
        #expect(result.branchName == "task/new-task-abcd")
        #expect(FileManager.default.fileExists(atPath: result.worktreePath))
    }

    @Test("createWorktree copies only ignored files matched by .worktreeinclude")
    func copiesOnlyIncludedIgnoredFiles() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        try writeFiles(
            [".gitignore": ".env*\nnode_modules/\n", ".worktreeinclude": ".env\n"],
            in: repoURL
        )
        _ = try await GitCLI.run(["add", ".gitignore"], in: repoURL)
        _ = try await GitCLI.run(["commit", "-m", "gitignore"], in: repoURL)
        try writeFiles(
            [".env": "SECRET=1\n", ".env.worktree": "PORT=1\n", "node_modules/pkg/index.js": "1"],
            in: repoURL
        )

        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")
        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Add env support",
            baseRef: "main"
        )

        #expect(result.copiedIgnoredFiles == [".env"])
        #expect(FileManager.default.fileExists(atPath: "\(result.worktreePath)/.env"))
        #expect(FileManager.default.fileExists(atPath: "\(result.worktreePath)/.env.worktree") == false)
    }

    @Test("copyIgnoredFiles copies nothing without .worktreeinclude")
    func copiesNothingWithoutIncludeFile() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        try writeFiles([".gitignore": ".env\n"], in: repoURL)
        _ = try await GitCLI.run(["add", ".gitignore"], in: repoURL)
        _ = try await GitCLI.run(["commit", "-m", "gitignore"], in: repoURL)
        try writeFiles([".env": "SECRET=1\n"], in: repoURL)
        let destination = root.appendingPathComponent("dest", isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let copied = try await TaskWorktreeService.copyIgnoredFiles(from: repoURL, to: destination)

        #expect(copied.isEmpty)
    }

    @Test("copyIgnoredFiles honours subdirectory and glob patterns but skips tracked and non-ignored files")
    func copiesGlobMatchesOnly() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        try writeFiles(
            [
                ".gitignore": "*.local\nconfig/*.key\n",
                ".worktreeinclude": "*.local\nconfig/*.key\nREADME.md\nnotes.txt\n",
                "tracked.local": "tracked\n",
            ],
            in: repoURL
        )
        _ = try await GitCLI.run(["add", "-f", ".gitignore", "tracked.local"], in: repoURL)
        _ = try await GitCLI.run(["commit", "-m", "ignore rules"], in: repoURL)
        try writeFiles(
            ["app/dev.local": "a", "config/db.key": "b", "config/other.txt": "c", "notes.txt": "d"],
            in: repoURL
        )
        let destination = root.appendingPathComponent("dest", isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let copied = try await TaskWorktreeService.copyIgnoredFiles(from: repoURL, to: destination)

        #expect(Set(copied) == ["app/dev.local", "config/db.key"])
        #expect(FileManager.default.fileExists(atPath: destination.appendingPathComponent("app/dev.local").path))
    }

    private func writeFiles(_ files: [String: String], in directory: URL) throws {
        for (path, contents) in files {
            let url = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try contents.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    @Test("attaching to a branch already checked out elsewhere is surfaced as a typed error")
    func rejectsAlreadyCheckedOutBranch() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        try await GitCLI.createBranch("shared", from: "main", at: repoURL)
        let firstWorktree = root.appendingPathComponent("first-wt")
        _ = try await GitCLI.run(["worktree", "add", firstWorktree.path, "shared"], in: repoURL)

        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        await #expect(throws: TaskWorktreeService.ServiceError.self) {
            try await TaskWorktreeService.createWorktree(
                for: project,
                taskName: "Second task",
                existingBranch: "shared"
            )
        }

        let branches = try await TaskWorktreeService.availableBranches(for: project)
        let shared = branches.first { $0.name == "shared" }
        #expect(shared?.isCheckedOut == true)
        #expect(shared?.checkedOutAt?.hasSuffix("/first-wt") == true)
    }

    @Test("availableBaseRefs lists local branches then remote-tracking branches")
    func availableBaseRefsListsLocalThenRemote() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let remoteURL = root.appendingPathComponent("remote.git")
        _ = try await GitCLI.run(["init", "--bare", remoteURL.path], in: root)
        _ = try await GitCLI.run(["remote", "add", "origin", remoteURL.path], in: repoURL)
        _ = try await GitCLI.run(["push", "origin", "main"], in: repoURL)
        try await GitCLI.createBranch("staging", from: "main", at: repoURL)
        _ = try await GitCLI.run(["push", "origin", "main:release"], in: repoURL)
        _ = try await GitCLI.run(["fetch", "origin"], in: repoURL)

        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")
        let baseRefs = try await TaskWorktreeService.availableBaseRefs(for: project)

        #expect(baseRefs.contains("main"))
        #expect(baseRefs.contains("staging"))
        #expect(baseRefs.contains("origin/main"))
        #expect(baseRefs.contains("origin/release"))
        #expect(try #require(baseRefs.firstIndex(of: "main")) < (baseRefs.firstIndex(of: "origin/main") ?? Int.max))
    }

    @Test("deleteTask runs teardown before removing the worktree directory")
    func teardownRunsBeforeRemoval() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Torn down",
            baseRef: "main"
        )

        let markerURL = root.appendingPathComponent("teardown-ran")
        let teardownCommand = "test -d '\(result.worktreePath)' && touch '\(markerURL.path)'"

        try await TaskWorktreeService.deleteTask(
            project: project,
            worktreePath: result.worktreePath,
            branchName: result.branchName,
            deleteLocalBranch: true,
            deleteRemoteBranch: false,
            teardownCommand: teardownCommand
        )

        #expect(FileManager.default.fileExists(atPath: markerURL.path))
        #expect(FileManager.default.fileExists(atPath: result.worktreePath) == false)
        #expect(try await GitCLI.branchExists(result.branchName, at: repoURL) == false)
    }

    @Test("deleteTask and archiveWorktree succeed when the worktree and branch were already removed")
    func removalToleratesVanishedWorktreeAndBranch() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Removed elsewhere",
            baseRef: "main"
        )
        try await GitCLI.removeWorktree(at: URL(fileURLWithPath: result.worktreePath), in: repoURL, force: true)
        try await GitCLI.deleteLocalBranch(result.branchName, at: repoURL, force: true)

        try await TaskWorktreeService.archiveWorktree(
            project: project,
            worktreePath: result.worktreePath,
            removeWorktree: true,
            teardownCommand: nil
        )
        try await TaskWorktreeService.deleteTask(
            project: project,
            worktreePath: result.worktreePath,
            branchName: result.branchName,
            deleteLocalBranch: true,
            deleteRemoteBranch: false,
            teardownCommand: nil
        )
    }

    @Test("pruneAndDetectVanished reports worktrees whose directories disappeared and cleans git metadata")
    func detectsVanishedWorktrees() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Vanishes",
            baseRef: "main"
        )

        try FileManager.default.removeItem(atPath: result.worktreePath)

        let vanished = try await TaskWorktreeService.pruneAndDetectVanished(
            project: project,
            worktreePaths: [result.worktreePath]
        )

        #expect(vanished == [result.worktreePath])

        let remaining = try await GitCLI.worktrees(at: repoURL)
        #expect(remaining.count == 1)
        #expect(remaining.first?.branch == "main")
    }

    @Test("syncStatus reports ahead/behind and flips merged once the branch is absorbed")
    func syncStatusReflectsMergeState() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Sync status",
            baseRef: "main"
        )
        let worktreeURL = URL(fileURLWithPath: result.worktreePath)
        try "work\n".write(to: worktreeURL.appendingPathComponent("work.txt"), atomically: true, encoding: .utf8)
        _ = try await GitCLI.run(["add", "."], in: worktreeURL)
        _ = try await GitCLI.run(["commit", "-m", "work"], in: worktreeURL)

        let beforeMerge = try await TaskWorktreeService.syncStatus(project: project, branchName: result.branchName, baseCommit: result.baseCommit)
        #expect(beforeMerge.ahead == 1)
        #expect(beforeMerge.behind == 0)
        #expect(beforeMerge.merged == false)

        _ = try await GitCLI.run(["merge", "--no-ff", "-m", "merge", result.branchName], in: repoURL)

        let afterMerge = try await TaskWorktreeService.syncStatus(project: project, branchName: result.branchName, baseCommit: result.baseCommit)
        #expect(afterMerge.merged == true)
    }

    @Test("syncStatus: a fresh branch that never moved off its base is not merged")
    func syncStatusFreshBranchIsNotMerged() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Fresh branch",
            baseRef: "main"
        )
        #expect(result.baseCommit != nil)

        let status = try await TaskWorktreeService.syncStatus(
            project: project,
            branchName: result.branchName,
            baseCommit: result.baseCommit
        )
        #expect(status.merged == false)
    }

    @Test("syncStatus: a branch fast-forward merged into its base is merged")
    func syncStatusFastForwardMergeIsMerged() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "FF merge",
            baseRef: "main"
        )
        let worktreeURL = URL(fileURLWithPath: result.worktreePath)
        try "work\n".write(to: worktreeURL.appendingPathComponent("work.txt"), atomically: true, encoding: .utf8)
        _ = try await GitCLI.run(["add", "."], in: worktreeURL)
        _ = try await GitCLI.run(["commit", "-m", "work"], in: worktreeURL)

        _ = try await GitCLI.run(["merge", "--ff-only", result.branchName], in: repoURL)

        let status = try await TaskWorktreeService.syncStatus(
            project: project,
            branchName: result.branchName,
            baseCommit: result.baseCommit
        )
        #expect(status.merged == true)
    }

    @Test("syncStatus: a branch with an unmerged commit is not merged")
    func syncStatusUnmergedCommitIsNotMerged() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Unmerged",
            baseRef: "main"
        )
        let worktreeURL = URL(fileURLWithPath: result.worktreePath)
        try "work\n".write(to: worktreeURL.appendingPathComponent("work.txt"), atomically: true, encoding: .utf8)
        _ = try await GitCLI.run(["add", "."], in: worktreeURL)
        _ = try await GitCLI.run(["commit", "-m", "work"], in: worktreeURL)

        let status = try await TaskWorktreeService.syncStatus(
            project: project,
            branchName: result.branchName,
            baseCommit: result.baseCommit
        )
        #expect(status.merged == false)
    }

    @Test("syncStatus: an in-place task on the base branch itself is never merged")
    func syncStatusInPlaceOnBaseIsNotMerged() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "In place",
            useWorktree: false
        )
        #expect(result.branchName == "main")

        let status = try await TaskWorktreeService.syncStatus(
            project: project,
            branchName: result.branchName,
            baseCommit: result.baseCommit
        )
        #expect(status.merged == false)
    }

    @Test("syncStatus: a legacy task with no recorded baseCommit falls back to the branch's reflog, then merges")
    func syncStatusLegacyNilBaseCommitUsesReflogFallback() async throws {
        let root = try TestRepo.makeTempDirectory()
        defer { TestRepo.removeTempDirectory(root) }

        let repoURL = try await TestRepo.makeRepo(in: root)
        let project = Project(id: 1, path: repoURL.path, displayName: "repo", baseRef: "main")

        let result = try await TaskWorktreeService.createWorktree(
            for: project,
            taskName: "Legacy",
            baseRef: "main"
        )
        let worktreeURL = URL(fileURLWithPath: result.worktreePath)
        try "work\n".write(to: worktreeURL.appendingPathComponent("work.txt"), atomically: true, encoding: .utf8)
        _ = try await GitCLI.run(["add", "."], in: worktreeURL)
        _ = try await GitCLI.run(["commit", "-m", "work"], in: worktreeURL)

        // No baseCommit passed — simulates a task persisted before that column existed.
        let beforeMerge = try await TaskWorktreeService.syncStatus(project: project, branchName: result.branchName)
        #expect(beforeMerge.merged == false)
        #expect(beforeMerge.resolvedBaseCommit == result.baseCommit)

        _ = try await GitCLI.run(["merge", "--no-ff", "-m", "merge", result.branchName], in: repoURL)

        let afterMerge = try await TaskWorktreeService.syncStatus(project: project, branchName: result.branchName)
        #expect(afterMerge.merged == true)
    }

    @Test("random task slugs are adjective-noun-hex built from slug-safe words")
    func randomTaskSlugShape() {
        let words = TaskWorktreeService.slugAdjectives + TaskWorktreeService.slugNouns
        #expect(words.allSatisfy { !$0.isEmpty && $0.allSatisfy { ("a"..."z").contains($0) } })
        #expect(Set(TaskWorktreeService.slugAdjectives).count == TaskWorktreeService.slugAdjectives.count)
        #expect(Set(TaskWorktreeService.slugNouns).count == TaskWorktreeService.slugNouns.count)

        let slug = TaskWorktreeService.randomTaskSlug()
        #expect(slug == TaskWorktreeService.slug(forTaskName: slug))
        #expect(slug.split(separator: "-").count == 3)
    }
}
