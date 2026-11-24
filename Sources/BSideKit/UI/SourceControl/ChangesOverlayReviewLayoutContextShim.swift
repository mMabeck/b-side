struct ChangesOverlayContext {
    let store: ChangesOverlayStore
    let palette: BSidePalette
    let task: TaskRecord
    let close: () -> Void
    let openInEditor: ((String) -> Void)?
    let openDiffInVSCode: ((ChangesTreeFile) -> Void)?
}
