import Foundation
import Testing

@testable import BSideKit

@Suite("SubagentStripRenderer")
struct SubagentStripRendererTests {
    private func makeRun(id: String, agent: String = "explorer", label: String = "Task", state: ChildRunState = .active, tools: [String] = []) -> ChildRun {
        var run = ChildRun(id: id, taskId: 1, agent: agent, taskLabel: label, startedAt: Date(timeIntervalSinceReferenceDate: 0))
        run.toolLines = tools
        run.state = state
        if state == .completed || state == .failed {
            run.endedAt = Date(timeIntervalSinceReferenceDate: 10)
        }
        return run
    }

    @Test("A single run renders the fixed row count, top-to-bottom border then label row")
    func singleRunRowCount() {
        let run = makeRun(id: "c1")
        let result = SubagentStripRenderer.render(runs: [run], viewedChildId: nil, columns: 120, now: Date(timeIntervalSinceReferenceDate: 5))
        #expect(result.lines.count == SubagentStripRenderer.totalRowCount)
        #expect(result.slots.count == 1)
        #expect(result.slots[0].childId == "c1")
    }

    @Test("Cards below the minimum width are dropped and counted as '+N more' in the label row")
    func overflowCardsCountedAsMore() {
        let runs = (0..<10).map { makeRun(id: "c\($0)") }
        let result = SubagentStripRenderer.render(runs: runs, viewedChildId: nil, columns: 80, now: Date())
        #expect(result.slots.count < runs.count)
        let labelLine = result.lines[SubagentStripRenderer.cardRowCount]
        #expect(labelLine.contains("more"))
    }

    @Test("Multi-line and wide-glyph tool lines keep every card row on one line at the card's width")
    func cardRowsStayAligned() {
        let heredoc = "python3 - <<'PY'\n\ts=open('Package.swift').read()\n\t\ts=s.replace(...)\nPY"
        let run = makeRun(id: "c1", label: "修复 🚀 strip", tools: [heredoc, "echo 🚀 構築"])
        let result = SubagentStripRenderer.render(runs: [run], viewedChildId: nil, columns: 40, now: Date(timeIntervalSinceReferenceDate: 5))
        let plainRows = result.lines.prefix(SubagentStripRenderer.cardRowCount).map {
            $0.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
        }
        for row in plainRows {
            #expect(row.rangeOfCharacter(from: .newlines) == nil)
            #expect(SubagentStripRenderer.cellWidth(of: row) == result.slots[0].columnRange.count)
        }
    }

    @Test("Each run state renders its own status row text", arguments: [
        (state: ChildRunState.active, now: 18.0, expectedSubstrings: ["working", "18s"]),
        (state: ChildRunState.blocked, now: 7.0, expectedSubstrings: ["waiting for you"]),
        (state: ChildRunState.completed, now: 999.0, expectedSubstrings: ["done", "10s"]),
        (state: ChildRunState.failed, now: 0.0, expectedSubstrings: ["failed"]),
    ])
    func statusRowReflectsRunState(state: ChildRunState, now: Double, expectedSubstrings: [String]) {
        let run = makeRun(id: "c1", state: state)
        let result = SubagentStripRenderer.render(runs: [run], viewedChildId: nil, columns: 120, now: Date(timeIntervalSinceReferenceDate: now))
        let statusRow = result.lines[SubagentStripRenderer.cardRowCount - 2]
        for substring in expectedSubstrings {
            #expect(statusRow.contains(substring))
        }
    }
}
