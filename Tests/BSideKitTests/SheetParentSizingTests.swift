import CoreGraphics
import Testing

@testable import BSideKit

struct SheetParentSizingTests {
    @Test("Sheet fills the parent minus the margin on each side but never drops below the minimum", arguments: [
        (parent: CGSize(width: 1700, height: 1000), expected: CGSize(width: 1644, height: 944)),
        (parent: CGSize(width: 900, height: 500), expected: CGSize(width: 1000, height: 600)),
    ])
    func sizeFollowsParentWithFloor(parent: CGSize, expected: CGSize) {
        let size = SheetParentSizing.size(parentContent: parent, margin: 28, minimum: CGSize(width: 1000, height: 600))
        #expect(size == expected)
    }
}
