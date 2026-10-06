import Testing

@testable import BSideKit

@Suite("Drawer terminal tabs")
struct TerminalTabsTests {
    private final class Tab {}

    @Test("Adding selects the new tab and stops at the cap")
    func addRespectsCap() {
        var tabs = TerminalTabs<Tab>()
        let all = (0..<TerminalTabs<Tab>.limit).map { _ in Tab() }
        var results: [Bool] = []
        for tab in all { results.append(tabs.add(tab)) }
        #expect(!results.contains(false))
        #expect(tabs.selected === all.last)
        let overflow = tabs.add(Tab())
        #expect(!overflow)
        #expect(tabs.items.count == TerminalTabs<Tab>.limit)
    }

    @Test("Closing selects the neighbour, keeps an unrelated selection, and empties cleanly")
    func closeMovesSelection() {
        var tabs = TerminalTabs<Tab>()
        let (a, b, c) = (Tab(), Tab(), Tab())
        [a, b, c].forEach { tabs.add($0) }

        tabs.select(b)
        tabs.close(b)
        #expect(tabs.selected === c)

        tabs.close(a)
        #expect(tabs.selected === c)

        tabs.close(c)
        #expect(tabs.selected == nil)
        #expect(tabs.items.isEmpty)
    }

    @Test("Next and previous wrap around")
    func cyclingWraps() {
        var tabs = TerminalTabs<Tab>()
        let (a, b) = (Tab(), Tab())
        tabs.add(a)
        tabs.add(b)
        tabs.selectNext()
        #expect(tabs.selected === a)
        tabs.selectPrevious()
        #expect(tabs.selected === b)
    }
}
