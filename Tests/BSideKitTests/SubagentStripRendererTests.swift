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
        (state: ChildRunState.active, now: 18.0, expectedSubstrings: ["⠴ 18s"]),
        (state: ChildRunState.blocked, now: 7.0, expectedSubstrings: ["waiting for you"]),
        (state: ChildRunState.completed, now: 999.0, expectedSubstrings: ["✔", "10s"]),
        (state: ChildRunState.failed, now: 0.0, expectedSubstrings: ["failed"]),
    ])
    func statusRowReflectsRunState(state: ChildRunState, now: Double, expectedSubstrings: [String]) {
        let run = makeRun(id: "c1", state: state)
        let result = SubagentStripRenderer.render(runs: [run], viewedChildId: nil, columns: 120, now: Date(timeIntervalSinceReferenceDate: now))
        let statusRow = plain(result.lines[SubagentStripRenderer.cardRowCount - 2])
        for substring in expectedSubstrings {
            #expect(statusRow.contains(substring))
        }
    }

    private func plain(_ line: String) -> String {
        line.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
    }

    @Test("Cards mirror Pi's inline card: magenta frame, dim task, earlier-items row, tool rows and a stats footer")
    func inlineCardLook() {
        var active = makeRun(id: "c1", agent: "planner1", label: "Plan admin page features", tools: (1...6).map { "read file\($0).swift" })
        active.statistics = RunStatistics(turns: 20, input: 40, output: 6400, cacheRead: 742_000, cacheWrite: 59_000, contextTokens: 60_000, model: "claude-bridge/claude-opus-5-5")
        var done = makeRun(id: "c2", agent: "builder1", label: "Fix it", state: .completed, tools: ["$ ls", "edit a.swift"])
        done.statistics = RunStatistics(turns: 3, output: 900, model: "m")
        let result = SubagentStripRenderer.render(runs: [active, done], viewedChildId: nil, columns: 170, now: Date(timeIntervalSinceReferenceDate: 82))
        let rows = result.lines.map(plain)

        let first = result.lines[0]
        #expect(first.contains("\u{1B}[35m┌─ "))
        #expect(first.contains("\u{1B}[35mplanner1"))
        #expect(first.contains("\u{1B}[2m · Plan admin page features"))
        #expect(rows[1].contains("... 3 earlier items"))
        #expect(rows[2].contains("→ read file4.swift"))
        #expect(result.lines[2].contains("\u{1B}[35m file4.swift"))
        #expect(rows[5].contains("⠴ 1m 22s · 20 turns ↑40 ↓6.4k R742k W59k ctx:60k claude-bridge/claude-opus-5-5"))
        #expect(rows[5].contains("✔ 10s · 3 turns ↓900 m"))
    }

    @Test("Cards use the theme colours Pi sends, with each part of a tool row in its own colour")
    func themeColors() {
        var run = makeRun(id: "c1")
        run.colors = CardColors(themeColors: .object([
            "accent": .string("#ff79c6"), "borderAccent": .string("#ff79c6"), "muted": .string("#6272a4"),
            "dim": .string("#4a4f6a"), "toolOutput": .string("#6272a4"), "warning": .string("nonsense"),
        ]))
        run.toolCallRows = [ToolCallRow(id: "t", name: "bash", spans: ToolCallLineFormatter.spans(
            toolName: "bash", args: ["command": .string("sleep 10"), "description": .string("Wait ten seconds")]
        ))]
        let lines = SubagentStripRenderer.render(runs: [run], viewedChildId: nil, columns: 80, now: Date(timeIntervalSinceReferenceDate: 5)).lines
        #expect(lines[0].contains("\u{1B}[38;2;255;121;198m┌─ "))
        #expect(lines[0].contains("\u{1B}[38;2;74;79;106m · Task"))
        #expect(lines[1].contains("\u{1B}[38;2;98;114;164mWait ten seconds"))
        #expect(run.colors.warning == CardColors().warning)
    }

    @Test("A failed tool row is drawn red and a run without statistics has a bare footer")
    func failedRowAndBareFooter() {
        var run = makeRun(id: "c1", tools: ["read a"])
        run.toolCallRows[0].state = .failed
        let result = SubagentStripRenderer.render(runs: [run], viewedChildId: nil, columns: 60, now: Date(timeIntervalSinceReferenceDate: 5))
        #expect(result.lines[1].contains("\u{1B}[31m a"))
        #expect(!plain(result.lines[SubagentStripRenderer.cardRowCount - 2]).contains("·"))
    }
}
