import Foundation

struct VSCodeIconThemeInfo: Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let label: String
    let url: URL
}

/// Parsed VS Code icon theme; `light` overrides are merged over the base maps at load.
struct VSCodeIconTheme: Sendable {
    struct Variant: Sendable {
        var file: String?
        var folder: String?
        var folderExpanded: String?
        var fileNames: [String: String] = [:]
        var fileExtensions: [String: String] = [:]
        var languageIds: [String: String] = [:]
        var folderNames: [String: String] = [:]
        var folderNamesExpanded: [String: String] = [:]

        init(json: [String: Any]) {
            file = json["file"] as? String
            folder = json["folder"] as? String
            folderExpanded = json["folderExpanded"] as? String
            fileNames = json["fileNames"] as? [String: String] ?? [:]
            fileExtensions = json["fileExtensions"] as? [String: String] ?? [:]
            languageIds = json["languageIds"] as? [String: String] ?? [:]
            folderNames = json["folderNames"] as? [String: String] ?? [:]
            folderNamesExpanded = json["folderNamesExpanded"] as? [String: String] ?? [:]
        }

        func overlaid(by other: Variant) -> Variant {
            var merged = self
            merged.file = other.file ?? file
            merged.folder = other.folder ?? folder
            merged.folderExpanded = other.folderExpanded ?? folderExpanded
            merged.fileNames.merge(other.fileNames) { $1 }
            merged.fileExtensions.merge(other.fileExtensions) { $1 }
            merged.languageIds.merge(other.languageIds) { $1 }
            merged.folderNames.merge(other.folderNames) { $1 }
            merged.folderNamesExpanded.merge(other.folderNamesExpanded) { $1 }
            return merged
        }
    }

    let definitions: [String: URL]
    let dark: Variant
    let light: Variant

    init?(data: Data, directory: URL) {
        guard let json = try? JSONSerialization.jsonObject(with: JSONC.stripped(data)) as? [String: Any],
            let rawDefinitions = json["iconDefinitions"] as? [String: [String: Any]]
        else { return nil }
        definitions = rawDefinitions.compactMapValues { entry in
            (entry["iconPath"] as? String).map { URL(fileURLWithPath: $0, relativeTo: directory).standardizedFileURL }
        }
        let base = Variant(json: json)
        dark = base
        light = (json["light"] as? [String: Any]).map { base.overlaid(by: Variant(json: $0)) } ?? base
    }

    init?(contentsOf url: URL) {
        guard let data = try? Data(contentsOf: url) else { return nil }
        self.init(data: data, directory: url.deletingLastPathComponent())
    }

    var hasSVGIcons: Bool { !definitions.isEmpty }

    func fileIconURL(forPath path: String, isLight: Bool) -> URL? {
        let variant = isLight ? light : dark
        let name = (path as NSString).lastPathComponent.lowercased()
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        var iconID = variant.fileNames[name]
        if iconID == nil {
            for start in parts.indices.dropFirst() {
                if let id = variant.fileExtensions[parts[start...].joined(separator: ".")] {
                    iconID = id
                    break
                }
            }
        }
        if iconID == nil, let language = VSCodeLanguages.languageID(forFileName: name) {
            iconID = variant.languageIds[language]
        }
        return url(for: iconID ?? variant.file)
    }

    func folderIconURL(forPath path: String, expanded: Bool, isLight: Bool) -> URL? {
        let variant = isLight ? light : dark
        let name = (path as NSString).lastPathComponent.lowercased()
        let named = expanded ? variant.folderNamesExpanded[name] : variant.folderNames[name]
        return url(for: named ?? (expanded ? variant.folderExpanded : variant.folder))
    }

    private func url(for iconID: String?) -> URL? {
        iconID.flatMap { definitions[$0] }
    }
}

enum VSCodeLanguages {
    static func languageID(forFileName name: String) -> String? {
        if let special = byName[name] { return special }
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return nil }
        return byExtension[String(name[name.index(after: dot)...])]
    }

    private static let byName = ["dockerfile": "dockerfile", "makefile": "makefile", "gnumakefile": "makefile"]

    private static let byExtension: [String: String] = [
        "swift": "swift", "ts": "typescript", "mts": "typescript", "cts": "typescript",
        "tsx": "typescriptreact", "js": "javascript", "mjs": "javascript", "cjs": "javascript",
        "jsx": "javascriptreact", "json": "json", "jsonc": "jsonc", "md": "markdown",
        "markdown": "markdown", "py": "python", "yaml": "yaml", "yml": "yaml", "html": "html",
        "htm": "html", "css": "css", "scss": "scss", "sh": "shellscript", "zsh": "shellscript",
        "bash": "shellscript", "go": "go", "rs": "rust", "java": "java", "kt": "kotlin",
        "kts": "kotlin", "c": "c", "h": "c", "cpp": "cpp", "cc": "cpp", "hpp": "cpp",
        "cs": "csharp", "rb": "ruby", "php": "php", "xml": "xml", "sql": "sql",
        "txt": "plaintext", "vue": "vue", "toml": "toml", "less": "less", "lua": "lua",
        "dockerfile": "dockerfile", "mk": "makefile",
    ]
}

enum JSONC {
    /// Removes `//` and `/* */` comments and trailing commas, leaving string contents intact.
    static func stripped(_ data: Data) -> Data {
        let bytes = [UInt8](data)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        var inString = false
        while i < bytes.count {
            let byte = bytes[i]
            if inString {
                out.append(byte)
                if byte == UInt8(ascii: "\\"), i + 1 < bytes.count {
                    out.append(bytes[i + 1])
                    i += 1
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                }
            } else if byte == UInt8(ascii: "\"") {
                inString = true
                out.append(byte)
            } else if byte == UInt8(ascii: "/"), i + 1 < bytes.count, bytes[i + 1] == UInt8(ascii: "/") {
                while i < bytes.count, bytes[i] != UInt8(ascii: "\n") { i += 1 }
                continue
            } else if byte == UInt8(ascii: "/"), i + 1 < bytes.count, bytes[i + 1] == UInt8(ascii: "*") {
                i += 2
                while i + 1 < bytes.count, !(bytes[i] == UInt8(ascii: "*") && bytes[i + 1] == UInt8(ascii: "/")) { i += 1 }
                i += 2
                continue
            } else if byte == UInt8(ascii: "}") || byte == UInt8(ascii: "]") {
                var last = out.count - 1
                while last >= 0, [0x20, 0x09, 0x0A, 0x0D].contains(out[last]) { last -= 1 }
                if last >= 0, out[last] == UInt8(ascii: ",") { out.remove(at: last) }
                out.append(byte)
            } else {
                out.append(byte)
            }
            i += 1
        }
        return Data(out)
    }

    static func string(forKey key: String, in data: Data) -> String? {
        let object = try? JSONSerialization.jsonObject(with: stripped(data)) as? [String: Any]
        return object?[key] as? String
    }
}

enum VSCodeIconThemeCatalog {
    struct Discovery: Sendable {
        var themes: [VSCodeIconThemeInfo] = []
        var activeThemeID: String?
    }

    static func discover(home: URL, builtInExtensions: URL) -> Discovery {
        let settings = home.appendingPathComponent("Library/Application Support/Code/User/settings.json")
        let active = (try? Data(contentsOf: settings)).flatMap { JSONC.string(forKey: "workbench.iconTheme", in: $0) }
        var themes = userThemes(in: home.appendingPathComponent(".vscode/extensions"))
        for theme in builtInThemes(in: builtInExtensions) where !themes.contains(where: { $0.id == theme.id }) {
            themes.append(theme)
        }
        themes.sort { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
        return Discovery(themes: themes, activeThemeID: active)
    }

    private struct Package {
        let directory: URL
        let identifier: String
        let version: String
        let themes: [VSCodeIconThemeInfo]
    }

    private static func packages(in root: URL) -> [Package] {
        let directories = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return directories.compactMap { directory in
            guard let data = try? Data(contentsOf: directory.appendingPathComponent("package.json")),
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let contributes = json["contributes"] as? [String: Any],
                let entries = contributes["iconThemes"] as? [[String: Any]]
            else { return nil }
            let themes = entries.compactMap { entry -> VSCodeIconThemeInfo? in
                guard let id = entry["id"] as? String, let label = entry["label"] as? String,
                    let path = entry["path"] as? String
                else { return nil }
                let url = URL(fileURLWithPath: path, relativeTo: directory).standardizedFileURL
                return VSCodeIconThemeInfo(id: id, label: label, url: url)
            }
            let identifier = "\(json["publisher"] as? String ?? "").\(json["name"] as? String ?? directory.lastPathComponent)"
            return Package(
                directory: directory, identifier: identifier.lowercased(),
                version: json["version"] as? String ?? "0", themes: themes)
        }
    }

    private static func userThemes(in root: URL) -> [VSCodeIconThemeInfo] {
        let registered = registeredDirectoryNames(in: root)
        let byExtension = Dictionary(grouping: packages(in: root), by: \.identifier)
        return byExtension.values.flatMap { versions -> [VSCodeIconThemeInfo] in
            let preferred = versions.first { registered.contains($0.directory.lastPathComponent) }
                ?? versions.max { $0.version.compare($1.version, options: .numeric) == .orderedAscending }
            return preferred?.themes ?? []
        }
    }

    private static func registeredDirectoryNames(in root: URL) -> Set<String> {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("extensions.json")),
            let entries = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return [] }
        return Set(entries.compactMap { $0["relativeLocation"] as? String })
    }

    private static func builtInThemes(in root: URL) -> [VSCodeIconThemeInfo] {
        packages(in: root).flatMap(\.themes).filter { VSCodeIconTheme(contentsOf: $0.url)?.hasSVGIcons == true }
    }
}
