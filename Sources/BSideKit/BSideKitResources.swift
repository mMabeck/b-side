import Foundation

enum BSideKitResources {
    /// SwiftPM's `Bundle.module` accessor traps when the bundle isn't at the `.app` root, so the packaged copy is preferred.
    static let bundle: Bundle =
        Bundle.main.url(forResource: "BSide_BSideKit", withExtension: "bundle").flatMap(Bundle.init(url:))
            ?? Bundle.module
}
