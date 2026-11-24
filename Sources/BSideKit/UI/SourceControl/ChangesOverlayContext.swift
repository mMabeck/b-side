import SwiftUI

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
