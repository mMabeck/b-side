import SwiftUI

enum ChangesOverlayLayout: String, CaseIterable, Identifiable {
    case classic
    case review
    case split

    static let storageKey = "settings.changes.overlayLayout"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .classic: return "Classic"
        case .review: return "Review"
        case .split: return "Split"
        }
    }
}

/// What the overlay shell hands to whichever layout is active.
struct ChangesOverlayContext {
    let store: ChangesOverlayStore
    let palette: BSidePalette
    let task: TaskRecord
    let close: () -> Void
    let openInEditor: ((String) -> Void)?
    /// `nil` when VS Code isn't installed.
    let openDiffInVSCode: ((ChangesTreeFile) -> Void)?
}
