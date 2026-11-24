import Foundation
import Testing

@testable import BSideKit

@Suite struct VSCodeIconThemeTests {
    private static func makeTheme() throws -> VSCodeIconTheme {
        let json = """
            {
              // comment
              "iconDefinitions": {
                "name": {"iconPath": "./name.svg"}, "dts": {"iconPath": "./dts.svg"},
                "ts": {"iconPath": "./ts.svg"}, "lang": {"iconPath": "./lang.svg"},
                "file": {"iconPath": "./file.svg"}, "dir": {"iconPath": "./dir.svg"},
                "open": {"iconPath": "./open.svg"}, "src": {"iconPath": "./src.svg"},
                "lightTs": {"iconPath": "./light-ts.svg"},
              },
              "file": "file", "folder": "dir", "folderExpanded": "open",
              "fileNames": {"package.json": "name"},
              "fileExtensions": {"d.ts": "dts", "ts": "ts"},
              "languageIds": {"swift": "lang"},
              "folderNames": {"src": "src"},
              "light": {"fileExtensions": {"ts": "lightTs"}},
            }
            """
        return try #require(VSCodeIconTheme(data: Data(json.utf8), directory: URL(fileURLWithPath: "/theme")))
    }

    @Test(
        "resolves files and folders like VS Code",
        arguments: [
            ("a/Package.json", false, "name.svg"),
            ("types/index.d.ts", false, "dts.svg"),
            ("main.ts", false, "ts.svg"),
            ("main.ts", true, "light-ts.svg"),
            ("App.swift", false, "lang.svg"),
            ("notes.xyz", false, "file.svg"),
        ])
    func fileResolution(path: String, isLight: Bool, expected: String) throws {
        let url = try Self.makeTheme().fileIconURL(forPath: path, isLight: isLight)
        #expect(url?.lastPathComponent == expected)
    }

    @Test("resolves folder names and expanded fallback")
    func folderResolution() throws {
        let theme = try Self.makeTheme()
        #expect(theme.folderIconURL(forPath: "App/Src", expanded: false, isLight: false)?.lastPathComponent == "src.svg")
        #expect(theme.folderIconURL(forPath: "src", expanded: true, isLight: false)?.lastPathComponent == "open.svg")
    }

    @Test("reads the icon theme from JSONC settings")
    func settingsParsing() {
        let settings = #"{ "url": "http://x", /* c */ "workbench.iconTheme": "material-icon-theme", }"#
        #expect(JSONC.string(forKey: "workbench.iconTheme", in: Data(settings.utf8)) == "material-icon-theme")
    }
}
