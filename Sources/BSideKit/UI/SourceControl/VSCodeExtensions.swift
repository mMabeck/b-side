import Foundation

/// Finds what installed VS Code extensions contribute (themes, icon themes), preferring the version VS Code has registered.
enum VSCodeExtensions {
    static let defaultBuiltInDirectory = URL(
        fileURLWithPath: "/Applications/Visual Studio Code.app/Contents/Resources/app/extensions")

    struct Contribution {
        let directory: URL
        let entry: [String: Any]

        func url(forPath path: String) -> URL {
            URL(fileURLWithPath: path, relativeTo: directory).standardizedFileURL
        }
    }

    static func settingsURL(home: URL) -> URL {
        home.appendingPathComponent("Library/Application Support/Code/User/settings.json")
    }

    static func settingsData(home: URL) -> Data? {
        try? Data(contentsOf: settingsURL(home: home))
    }

    static func userContributions(_ key: String, home: URL) -> [Contribution] {
        let root = home.appendingPathComponent(".vscode/extensions")
        let registered = registeredDirectoryNames(in: root)
        let byExtension = Dictionary(grouping: packages(in: root), by: \.identifier)
        return byExtension.values.flatMap { versions -> [Contribution] in
            let preferred = versions.first { registered.contains($0.directory.lastPathComponent) }
                ?? versions.max { $0.version.compare($1.version, options: .numeric) == .orderedAscending }
            return preferred?.contributions(key) ?? []
        }
    }

    static func builtInContributions(_ key: String, in root: URL) -> [Contribution] {
        packages(in: root).flatMap { $0.contributions(key) }
    }

    private struct Package {
        let directory: URL
        let identifier: String
        let version: String
        let contributes: [String: Any]

        func contributions(_ key: String) -> [Contribution] {
            (contributes[key] as? [[String: Any]] ?? []).map { Contribution(directory: directory, entry: $0) }
        }
    }

    private static func packages(in root: URL) -> [Package] {
        let directories = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return directories.compactMap { directory in
            guard let data = try? Data(contentsOf: directory.appendingPathComponent("package.json")),
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let contributes = json["contributes"] as? [String: Any]
            else { return nil }
            let identifier = "\(json["publisher"] as? String ?? "").\(json["name"] as? String ?? directory.lastPathComponent)"
            return Package(
                directory: directory, identifier: identifier.lowercased(),
                version: json["version"] as? String ?? "0", contributes: contributes)
        }
    }

    private static func registeredDirectoryNames(in root: URL) -> Set<String> {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("extensions.json")),
            let entries = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return [] }
        return Set(entries.compactMap { $0["relativeLocation"] as? String })
    }
}
