import Foundation

enum DiffLanguageDetector {
    static func language(forPath path: String) -> String? {
        let name = (path as NSString).lastPathComponent
        if let byName = languagesByFileName[name.lowercased()] {
            return byName
        }
        let ext = (path as NSString).pathExtension.lowercased()
        guard !ext.isEmpty else { return nil }
        return languagesByExtension[ext]
    }

    private static let languagesByFileName: [String: String] = [
        "dockerfile": "dockerfile",
        "makefile": "makefile",
    ]

    private static let languagesByExtension: [String: String] = [
        "swift": "swift",
        "m": "objectivec",
        "mm": "objectivec",
        "h": "c",
        "c": "c",
        "cpp": "cpp",
        "cc": "cpp",
        "cxx": "cpp",
        "hpp": "cpp",
        "hh": "cpp",
        "cs": "csharp",
        "py": "python",
        "rb": "ruby",
        "go": "go",
        "rs": "rust",
        "java": "java",
        "kt": "kotlin",
        "kts": "kotlin",
        "scala": "scala",
        "js": "javascript",
        "mjs": "javascript",
        "cjs": "javascript",
        "jsx": "javascript",
        "ts": "typescript",
        "tsx": "typescript",
        "php": "php",
        "pl": "perl",
        "sh": "bash",
        "bash": "bash",
        "zsh": "bash",
        "json": "json",
        "yaml": "yaml",
        "yml": "yaml",
        "toml": "toml",
        "html": "xml",
        "htm": "xml",
        "xml": "xml",
        "css": "css",
        "scss": "scss",
        "less": "less",
        "sql": "sql",
        "md": "markdown",
        "markdown": "markdown",
        "lua": "lua",
        "r": "r",
        "dart": "dart",
        "ex": "elixir",
        "exs": "elixir",
        "erl": "erlang",
        "hs": "haskell",
        "clj": "clojure",
        "cljs": "clojure",
        "gradle": "gradle",
        "graphql": "graphql",
        "proto": "protobuf",
        "tex": "latex",
        "jl": "julia",
        "nix": "nix",
        "vb": "vbnet",
        "makefile": "makefile",
        "gherkin": "gherkin",
        "feature": "gherkin",
        "diff": "diff",
        "patch": "diff",
    ]
}
