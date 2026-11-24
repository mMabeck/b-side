import AppKit
import Observation

enum CodeStyleSettings {
    static let codeFontKey = "settings.appearance.codeFont"
    static let syntaxColorsKey = "settings.appearance.syntaxColors"
    static let followVSCode = "followVSCode"
    static let systemFont = "system"
    static let bSideColors = "bside"
    static let themePrefix = "theme:"

    static func selection(forThemeID id: String) -> String { themePrefix + id }
}

/// VS Code's editor font and colour themes, read off the main actor and refreshed when `settings.json` changes.
@MainActor
@Observable
final class CodeStyleStore {
    static let shared = CodeStyleStore()

    private(set) var themes: [VSCodeColorThemeInfo] = []
    private var vsCodeFont: CodeFontStyle?
    private var activeThemeID: String?
    private var schemes: [URL: SyntaxScheme] = [:]
    @ObservationIgnored private var loading: Set<URL> = []
    @ObservationIgnored private var settingsStamp: Date??
    @ObservationIgnored private var generation = 0

    @ObservationIgnored private let home: URL
    @ObservationIgnored private let builtInExtensions: URL

    init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        builtInExtensions: URL = VSCodeExtensions.defaultBuiltInDirectory
    ) {
        self.home = home
        self.builtInExtensions = builtInExtensions
    }

    func prepare() {
        let url = VSCodeExtensions.settingsURL(home: home)
        let stamp = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        guard settingsStamp != .some(stamp) else { return }
        settingsStamp = .some(stamp)
        generation += 1
        let (home, builtIn, generation) = (home, builtInExtensions, generation)
        Task {
            let loaded = await Task.detached {
                let settings = VSCodeExtensions.settingsData(home: home).map(VSCodeEditorSettings.init(settingsData:)) ?? VSCodeEditorSettings()
                return (settings.fontStyle(), settings.colorTheme, VSCodeColorThemeCatalog.discover(home: home, builtInExtensions: builtIn))
            }.value
            guard generation == self.generation else { return }
            vsCodeFont = loaded.0
            activeThemeID = loaded.1
            themes = loaded.2
            schemes = [:]
            loading = []
        }
    }

    func fontStyle(for selection: String) -> CodeFontStyle {
        selection == CodeStyleSettings.systemFont ? .system : vsCodeFont ?? .system
    }

    func syntaxScheme(for selection: String, isDark: Bool) -> SyntaxScheme {
        let id: String?
        switch selection {
        case CodeStyleSettings.bSideColors: return .bSide(isDark: isDark)
        case CodeStyleSettings.followVSCode: id = activeThemeID
        default: id = selection.hasPrefix(CodeStyleSettings.themePrefix) ? String(selection.dropFirst(CodeStyleSettings.themePrefix.count)) : nil
        }
        guard let info = themes.first(where: { $0.id == id || $0.label == id }), info.isDark == isDark else {
            return .bSide(isDark: isDark)
        }
        if let scheme = schemes[info.url] { return scheme }
        load(info)
        return .bSide(isDark: isDark)
    }

    private func load(_ info: VSCodeColorThemeInfo) {
        guard loading.insert(info.url).inserted else { return }
        let generation = generation
        Task {
            let scheme = await Task.detached {
                VSCodeColorTheme(contentsOf: info.url)?.syntaxScheme(id: "vscode:" + info.url.path, isDark: info.isDark)
            }.value
            guard generation == self.generation, let scheme else { return }
            schemes[info.url] = scheme
        }
    }
}
