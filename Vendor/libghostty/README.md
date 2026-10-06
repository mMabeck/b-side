# libghostty

Vendored Swift wrapper around Ghostty's embedding API, plus the pipeline that
builds `GhosttyKit.xcframework` from upstream.

## Origin

- Swift sources: [Lakr233/libghostty-spm](https://github.com/Lakr233/libghostty-spm)
  tag `1.6.20260922` (commit `b7f888e3baf8585ea9d590ab1a45b49475e00d1c`), MIT,
  see `LICENSE`. Vendored: `GhosttyKit` (C module shim), `GhosttyTerminal`
  (AppKit paths only; iOS/UIKit-only files dropped) and `GhosttyTheme`.
  Dropped: `ShellCraftKit`, tests, the example app and non-macOS build scripts.
- Local changes: `MSDisplayLink` replaced by a native `NSView` display link in
  `TerminalSurfaceCoordinator`; macOS-only manifest with a local binary target.
- Ghostty: [ghostty-org/ghostty](https://github.com/ghostty-org/ghostty) commit
  `3c47ca159368eb4a860ffe5333abdf4a85b2767b` (`Ghostty.ref`), patched by
  `Patches/ghostty/` (originals from libghostty-spm).

## Building the binary

`GhosttyKit.xcframework` is not committed. From the repository root:

```sh
scripts/build-ghostty.sh
```

It needs Zig 0.16.0 (`ZIG` env var, `PATH`, or `~/.local/zig/*/zig`) and the
Xcode Metal Toolchain. The result is stamped with a hash of `Ghostty.ref`,
`Patches/` and `Script/`; an unchanged stamp skips the build.
