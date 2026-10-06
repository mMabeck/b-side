struct TerminalTabs<Element: AnyObject> {
    static var limit: Int { 4 }

    private(set) var items: [Element] = []
    private(set) var selectedIndex: Int?

    var selected: Element? { selectedIndex.map { items[$0] } }
    var canAdd: Bool { items.count < Self.limit }

    @discardableResult
    mutating func add(_ element: Element) -> Bool {
        guard canAdd else { return false }
        items.append(element)
        selectedIndex = items.count - 1
        return true
    }

    mutating func select(_ element: Element) {
        guard let index = items.firstIndex(where: { $0 === element }) else { return }
        selectedIndex = index
    }

    mutating func selectNext() { cycle(by: 1) }
    mutating func selectPrevious() { cycle(by: -1) }

    /// The neighbour that follows the closed tab (or precedes it, at the end) takes the selection.
    mutating func close(_ element: Element) {
        guard let index = items.firstIndex(where: { $0 === element }) else { return }
        let wasSelected = selectedIndex == index
        let previouslySelected = selected
        items.remove(at: index)
        if items.isEmpty {
            selectedIndex = nil
        } else if wasSelected {
            selectedIndex = min(index, items.count - 1)
        } else if let previouslySelected {
            selectedIndex = items.firstIndex { $0 === previouslySelected }
        }
    }

    private mutating func cycle(by step: Int) {
        guard let selectedIndex, items.count > 1 else { return }
        self.selectedIndex = (selectedIndex + step + items.count) % items.count
    }
}

extension TerminalTabs: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selectedIndex == rhs.selectedIndex
            && lhs.items.count == rhs.items.count
            && zip(lhs.items, rhs.items).allSatisfy { $0 === $1 }
    }
}
