# B-Side

macOS-only native Swift app that runs Pi agent sessions in
embedded libghostty terminals, one per task, organised around git branches and
worktrees. Visual identity is in [`docs/brand.md`](docs/brand.md).

## Stack

- Swift 6 (tools 6.2), SwiftPM, macOS 26+ (Liquid Glass), **arm64 only** (the
  libghostty XCFramework is arm64).
- SwiftUI + AppKit; structured concurrency, not Combine.
- GRDB (SQLite) with explicit migrations and foreign-key cascades.
- libghostty: wrapper vendored in `Vendor/libghostty` (from libghostty-spm 1.6.20260922), with
  `GhosttyKit.xcframework` built from upstream Ghostty at `Vendor/libghostty/Ghostty.ref`.
- Tests use Swift Testing (`@Test`, `#expect`), not XCTest assertions.

## Layout

| Path | Purpose |
| --- | --- |
| `Sources/BSide/` | App entry point only (`BSideApp.swift`). |
| `Sources/BSideKit/` | Everything else; the testable library. |
| `BSideKit/Git/` | `GitCLI`, a thin wrapper over the `git` binary. |
| `BSideKit/Persistence/` | `AppDatabase`, `Migrations`. |
| `BSideKit/State/` | `ProjectsStore`: project/task selection. |
| `BSideKit/Tasks/` | Worktree creation (copies git-ignored files matched by the project's `.worktreeinclude`, nothing without one), Pi launch/resume, auto-rename, `.bside/config.json`. |
| `BSideKit/Terminal/` | libghostty interop and theming. |
| `BSideKit/Subagents/` | Loopback HTTP/JSONL feed of Pi child events, card strip, pane swap. |
| `Vendor/libghostty/` | Vendored libghostty Swift wrapper, Ghostty pin (`Ghostty.ref`), patches and build scripts. |
| `scripts/build-ghostty.sh` | Builds `Vendor/libghostty/GhosttyKit.xcframework` (gitignored) from upstream; stamp-skipped when unchanged. |
| `scripts/bundle.sh` | Release build + `dist/B-Side.app` assembly. |
| `VERSION`, `scripts/release.sh` | App version; bump, commit and tag a release (tag push publishes it). |
| `.github/workflows/` | CI (build, test, launch smoke test) and tag-triggered GitHub Release. |
| `assets/theme/` | Bundled Ghostty themes (`b-side.conf`, `b-side-paper.conf`). |
| `.bside/config.json` | This repo's own B-Side project config (task defaults). Tracked. |

## Running it

```sh
./scripts/build-ghostty.sh   # once (and after a Ghostty pin/patch change); needs Zig 0.16.0
swift build
./scripts/bundle.sh && open dist/B-Side.app
```

`./scripts/launch-test.sh` builds the current checkout as "B-Side Test"
(own bundle id, settings and data) and opens it beside the real app,
replacing any older test copy. On first run `BSideSeed` adds two sample
projects with three tasks and pending changes; `--reset` wipes and reseeds.

Use the bundle, not `swift run`: the Settings scene and notifications need a
real bundle identifier. A clean release build can take ~10 minutes.

## Releasing

`./scripts/release.sh patch|minor|major|X.Y.Z[-pre]` on a clean `main` bumps
`VERSION`, commits and tags; `git push origin main vX.Y.Z` then publishes a
GitHub Release (DMG, zip, `SHA256SUMS`). Pushing needs explicit permission.
The tag must match `VERSION` and be on `main`. Builds are not notarized.

## Testing

```sh
swift test
swift test --filter GitCLITests
```

- Requires full Xcode, not the Command Line Tools (CLT lacks Swift Testing).
  `xcode-select -p` must point inside `Xcode.app`; otherwise prefix with
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- Git tests build throwaway repos with `TestRepo` in `TestSupport.swift`.
- Wait for GRDB observation by polling (~20 ms interval, 5 s timeout), never a
  fixed sleep.
- Snapshot tests set window appearance explicitly and poll for settled pixels.
  Use fully offscreen windows and programmatic APIs only — no OS-level
  synthetic clicks or keystrokes. Run a suspected flake in isolation too.
- Terminal PTYs start only once attached to a view; terminal tests need a real
  offscreen `NSWindow`.
- Use a per-test `UserDefaults(suiteName:)`; leaked `settings.appearance.*`
  keys contaminate snapshots. Inject sound playback as a no-op.
- Keep the suite lean (cut from 535 to 270 tests in Sept 2026; don't regrow
  it). Add a test only for a distinct behaviour or a real regression, not for
  each edge case of a change. Fold same-shape cases into one
  `@Test(arguments:)`. Don't test constants, shortcuts, default values,
  rawValues, or plain round-trips. Extend an existing snapshot rather than
  adding one (keep 2–3 total), and no wall-clock timing assertions.
  Delete throwaway visual-inspection tests before committing.

## Conventions

- Conventional Commits with a scope, e.g. `fix(subagents): ...`.
- Keep comments and tests to a minimum. Code should speak for itself through
  clear names and small, focused functions; rename or extract before
  reaching for a comment.
- Comments are rare and short: only a non-obvious why, an AppKit/libghostty
  quirk, or a concurrency/ordering invariant. At most 1–3 lines, and
  none that restate the name or signature. No `- Parameter`/`- Returns:`
  blocks on internal helpers, no history ("used to", "no longer"), and no
  references to tests, reviews, or tasks. A test's `@Test("...")` string is
  its documentation; don't repeat it in a comment.
- Work on a feature branch; merge current `main` into it, verify there, then
  fast-forward `main`. Diff against local `main`. Don't push to `origin`
  or publish without explicit permission.
- Native-first UI: standard controls and system text, keep VoiceOver and
  reduced-motion support. Justify any custom replacement of a system control.
- Maintained, common dependencies are fine; minimising dependency count is not
  a goal.

## Gotchas

- **Only `Terminal/GhosttyBridge.swift` may `import GhosttyTerminal`.** All
  libghostty interop stays there.
- **Don't bump `Vendor/libghostty/Ghostty.ref` incidentally.** The embedding API is unstable
  upstream; a bump is a deliberate, reviewed change.
- **Never relaunch, replace, or quit a running B-Side** — it may host the Pi
  session doing the work. Rebuild and let the user reopen it.
- **Ghostty sees shortcuts before the AppKit menu.** A new app shortcut that
  collides with a Ghostty binding must be added to
  `GhosttyBridge.appOwnedKeybinds`; an unbind alone fails under Pi's kitty
  keyboard mode. `MainMenuKeyRouter` offers Cmd/Ctrl keys to the menu first.
- **One invalid Ghostty config directive rejects the whole config.** Validate
  against a real host's `lastConfigurationIssue`, not the generated text. Pass
  colours via `theme:`; `terminalConfiguration:` colours can be overwritten.
- **Appearance follows the chosen theme, never macOS light/dark.** Theme each
  separate window and sheet explicitly. Sidebars and the title bar are
  Liquid Glass system chrome, so they sample the desktop behind the window on
  top of that appearance; only content surfaces (main area, sheets, the
  terminal) render fully opaque in the theme's own colours.
- **Keep `.commands` on the `WindowGroup`**, not `Settings`, or menu entries
  duplicate and shortcuts go dead.
- **Keep `SubagentPaneStore.maxPanesPerTask = 4`.** Higher counts crashed
  libghostty in tests.
- **Resume Pi by transcript path**, never by falling back to
  `pi --session-id <uuid>` in another cwd — Pi silently creates an empty
  session. Transcripts can reach 40 MB; don't scan them on the main actor.
- **Guard async terminal creation** (`ConversationLaunchGate` in
  `MainAreaView.swift`) or duplicate conversations and orphaned PTYs appear.
- **Don't write observed properties in a SwiftUI `body`, and don't capture
  state in `onAppear` closures** for click/tick handlers — both caused render
  loops or stale behaviour in the subagent strip.
- **`GitCLI` must wait for EOF on both pipes and process exit**, or output
  truncates. Persist DB fields after each successful git step so partial
  failures don't desync state.
- **Auto-rename changes a task's title and app-created branch, not its
  worktree directory** (`<adjective>-<noun>-<4 hex>` stays, e.g. `quiet-otter-3f9a`).
- **`bundle.sh` must ad-hoc sign the assembled `.app`.** With only the
  linker's signature (identifier `BSide`, Info.plist unbound),
  usernotificationsd rejects every request (`addRequest not allowed`).
  Run `scripts/make-signing-identity.sh` once per machine: with a stable
  self-signed identity, macOS privacy grants (e.g. Documents) survive rebuilds
  and worktree switches; ad-hoc signing re-prompts after every build.
- **After moving the checkout**, run `git worktree repair` and
  `swift package reset`; SwiftPM caches absolute XCFramework paths.
