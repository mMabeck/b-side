import AppKit
import Foundation
import Testing

@testable import BSideKit

struct VSCodeCodeStyleTests {
    @Test(
        "A font list keeps its order, drops quotes and survives commas inside quotes",
        arguments: [
            ("Menlo, Monaco, 'Courier New', monospace", ["Menlo", "Monaco", "Courier New", "monospace"]),
            ("\"Fira Code, Mono\" , JetBrains Mono", ["Fira Code, Mono", "JetBrains Mono"]),
        ])
    func parsesFontFamilies(list: String, expected: [String]) {
        #expect(VSCodeEditorSettings.families(in: list) == expected)
    }

    @Test("An include chain and an inline rule resolve by longest dot-prefix, later rules winning ties")
    func resolvesScopesAcrossIncludes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try """
        // base
        { "colors": { "editor.foreground": "#112233" },
          "tokenColors": [
            { "scope": "keyword", "settings": { "foreground": "#FF0000" } },
            { "scope": ["string", "comment"], "settings": { "foreground": "#00FF00", "fontStyle": "italic" } },
          ] }
        """.write(to: directory.appendingPathComponent("base.json"), atomically: true, encoding: .utf8)
        try """
        { "include": "./base.json",
          "tokenColors": [
            { "scope": "keyword.control, storage.type", "settings": { "foreground": "#0000FF" } },
            { "scope": "meta.block string", "settings": { "foreground": "#FFFFFF" } },
          ] }
        """.write(to: directory.appendingPathComponent("child.json"), atomically: true, encoding: .utf8)

        let theme = try #require(VSCodeColorTheme(contentsOf: directory.appendingPathComponent("child.json")))
        func hex(_ scope: String) -> String? {
            theme.style(forScope: scope)?.color.flatMap { $0.usingColorSpace(.sRGB) }.map {
                String(format: "%02X%02X%02X", Int($0.redComponent * 255), Int($0.greenComponent * 255), Int($0.blueComponent * 255))
            }
        }
        #expect(hex("keyword.control.swift") == "0000FF")
        #expect(hex("keyword.operator") == "FF0000")
        #expect(hex("string.quoted") == "00FF00")
        #expect(theme.style(forScope: "comment")?.fontStyle == .italic)
        #expect(hex("variable") == nil)
        #expect(theme.foreground != nil)
    }
}
