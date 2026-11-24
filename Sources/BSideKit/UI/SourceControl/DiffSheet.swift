import AppKit
import SwiftUI

struct DiffSheet: View {
    let title: String
    let subtitle: String
    let diffText: String
    let isBinary: Bool
    let isTruncated: Bool
    var errorMessage: String?
    /// Set for a single-file diff so it is syntax-highlighted; a commit's multi-file diff is not.
    var filePath: String?
    var onOpenInEditor: (() -> Void)?

    @ObservedObject private var theme: GhosttyResolvedTheme = .shared
    @AppStorage(CodeStyleSettings.codeFontKey) private var codeFont = CodeStyleSettings.followVSCode
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .top, spacing: 0) {
                    if isTruncated {
                        truncationBanner
                    }
                }
                .navigationTitle(title)
                .navigationSubtitle(subtitle)
                .toolbar {
                    ToolbarItemGroup(placement: .confirmationAction) {
                        if let onOpenInEditor {
                            Button("Open in Editor", action: onOpenInEditor)
                        }
                        Button("Done") { dismiss() }
                            .keyboardShortcut(.defaultAction)
                    }
                }
        }
        .frame(minWidth: 640, minHeight: 480)
        .onAppear { CodeStyleStore.shared.prepare() }
        // Its own `NSWindow` needs the palette applied directly, or system-drawn text renders in light `aqua`.
        .themedWindow(theme.palette)
        .onExitCommand { dismiss() }
        .closesSheetOnCommandW { dismiss() }
    }

    private var plainFontStyle: CodeFontStyle {
        CodeStyleStore.shared.fontStyle(for: codeFont)
    }

    @ViewBuilder
    private var content: some View {
        if let errorMessage {
            centeredMessage("Couldn’t load diff: \(errorMessage)")
        } else if isBinary {
            centeredMessage("Binary file — no text diff")
        } else if diffText.isEmpty {
            centeredMessage("No changes")
        } else {
            if let filePath {
                DiffPaneView(
                    diffText: diffText, rows: UnifiedDiffRenderer.parse(diffText), filePath: filePath, palette: theme.palette)
            } else {
                let fontStyle = plainFontStyle
                DiffTextView(
                    attributedText: UnifiedDiffRenderer.render(diffText, palette: theme.palette, fontStyle: fontStyle),
                    palette: theme.palette, gutterFont: fontStyle.gutter)
            }
        }
    }

    private func centeredMessage(_ message: String) -> some View {
        SheetCenteredMessage(message: message, palette: theme.palette)
    }

    private var truncationBanner: some View {
        SheetTruncationBanner(palette: theme.palette)
    }

}
