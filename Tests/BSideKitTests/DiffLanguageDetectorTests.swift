import Testing

@testable import BSideKit

struct DiffLanguageDetectorTests {
    @Test("Language is picked from the file extension, case-insensitively", arguments: [
        ("Sources/App.swift", "swift"),
        ("script.PY", "python"),
        ("index.tsx", "typescript"),
        ("styles.scss", "scss"),
        ("README.md", "markdown"),
        ("Dockerfile", "dockerfile"),
        ("nested/path/Makefile", "makefile"),
        ("no-extension", nil),
        ("unknown.zzz", nil),
    ])
    private func languageForPath(path: String, expected: String?) {
        #expect(DiffLanguageDetector.language(forPath: path) == expected)
    }
}
