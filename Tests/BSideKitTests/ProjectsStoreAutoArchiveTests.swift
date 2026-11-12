import Foundation
import Testing

@testable import BSideKit

@MainActor
@Suite("ProjectsStore auto-archive")
struct ProjectsStoreAutoArchiveTests {
    private struct Case: Sendable {
        let name: String
        let ageDays: Double?
        let days: Int
        let excluded: Bool
        let archived: Bool
    }

    @Test(
        "Selects only stale, non-excluded tasks",
        arguments: [
            Case(name: "stale", ageDays: 10, days: 7, excluded: false, archived: true),
            Case(name: "recent", ageDays: 2, days: 7, excluded: false, archived: false),
            Case(name: "nil activity", ageDays: nil, days: 7, excluded: false, archived: false),
            Case(name: "excluded", ageDays: 10, days: 7, excluded: true, archived: false),
            Case(name: "never", ageDays: 100, days: 0, excluded: false, archived: false),
        ]
    )
    private func selection(_ c: Case) {
        let now = Date()
        let task = TaskRecord(
            id: 1, projectId: 1, name: c.name, branchName: "b", worktreePath: "/tmp/w",
            harness: "claude", permissionLevel: "default",
            lastActivityAt: c.ageDays.map { now.addingTimeInterval(-$0 * 86_400) }
        )
        let result = ProjectsStore.tasksToAutoArchive([task], now: now, days: c.days, excluding: c.excluded ? [1] : [])
        #expect(result.isEmpty == !c.archived)
    }
}
