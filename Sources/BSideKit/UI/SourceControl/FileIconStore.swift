import AppKit
import Observation

enum FileIconSettings {
    static let key = "settings.appearance.fileIcons"
    static let followVSCode = "followVSCode"
    static let macOS = "macOS"
    static let themePrefix = "theme:"

    static func selection(forThemeID id: String) -> String { themePrefix + id }
}

@MainActor
@Observable
final class FileIconStore {
    static let shared = FileIconStore()

    private(set) var discovery: VSCodeIconThemeCatalog.Discovery?
    private var themes: [URL: VSCodeIconTheme] = [:]
    @ObservationIgnored private var started = false
    @ObservationIgnored private var loading: Set<URL> = []
    @ObservationIgnored private var images: [URL: NSImage?] = [:]

    @ObservationIgnored private let home: URL
    @ObservationIgnored private let builtInExtensions: URL

    init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        builtInExtensions: URL = URL(
            fileURLWithPath: "/Applications/Visual Studio Code.app/Contents/Resources/app/extensions")
    ) {
        self.home = home
        self.builtInExtensions = builtInExtensions
    }

    var installedThemes: [VSCodeIconThemeInfo] { discovery?.themes ?? [] }

    func prepare() {
        guard !started else { return }
        started = true
        let (home, builtIn) = (home, builtInExtensions)
        Task {
            let result = await Task.detached { VSCodeIconThemeCatalog.discover(home: home, builtInExtensions: builtIn) }.value
            discovery = result
        }
    }

    func icon(forFile path: String, selection: String, isLight: Bool) -> NSImage {
        let url = theme(for: selection).flatMap { $0.0.fileIconURL(forPath: path, isLight: isLight) }
        return url.flatMap(image(at:)) ?? MacOSFileIconProvider.shared.icon(forFile: path)
    }

    func folderIcon(forPath path: String, expanded: Bool, selection: String, isLight: Bool) -> NSImage {
        let url = theme(for: selection).flatMap {
            $0.0.folderIconURL(forPath: path, expanded: expanded, isLight: isLight)
        }
        return url.flatMap(image(at:)) ?? MacOSFileIconProvider.shared.folderIcon(expanded: expanded)
    }

    private func theme(for selection: String) -> (VSCodeIconTheme, URL)? {
        prepare()
        guard let discovery else { return nil }
        let id: String?
        switch selection {
        case FileIconSettings.macOS: return nil
        case FileIconSettings.followVSCode: id = discovery.activeThemeID
        default: id = selection.hasPrefix(FileIconSettings.themePrefix) ? String(selection.dropFirst(FileIconSettings.themePrefix.count)) : nil
        }
        guard let info = discovery.themes.first(where: { $0.id == id }) else { return nil }
        if let theme = themes[info.url] { return (theme, info.url) }
        load(info.url)
        return nil
    }

    private func load(_ url: URL) {
        guard loading.insert(url).inserted else { return }
        Task {
            let theme = await Task.detached { VSCodeIconTheme(contentsOf: url) }.value
            themes[url] = theme
        }
    }

    private func image(at url: URL) -> NSImage? {
        if let cached = images[url] { return cached }
        let image = NSImage(contentsOf: url)
        image?.size = NSSize(width: 16, height: 16)
        images[url] = image
        return image
    }
}
