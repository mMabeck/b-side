#!/bin/bash
# Builds Vendor/libghostty/GhosttyKit.xcframework from upstream Ghostty at the
# commit pinned in Vendor/libghostty/Ghostty.ref, with the vendored patches.
#
# Env:
#   ZIG                   zig binary (default: PATH, then ~/.local/zig/*/zig)
#   BSIDE_GHOSTTY_CACHE   clone + zig caches (default: ~/Library/Caches/b-side)
#   GHOSTTY_SOURCE        use this existing Ghostty checkout instead of the cache clone
#   GHOSTTY_FORCE_BUILD=1 rebuild even when the stamp matches
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
VENDOR_DIR="$REPO_ROOT/Vendor/libghostty"
OUTPUT="$VENDOR_DIR/GhosttyKit.xcframework"
STAMP_FILE="$VENDOR_DIR/GhosttyKit.xcframework.stamp"
REQUIRED_ZIG=0.16.0

CACHE_DIR=${BSIDE_GHOSTTY_CACHE:-$HOME/Library/Caches/b-side}
GHOSTTY_REF=$(tr -d '[:space:]' < "$VENDOR_DIR/Ghostty.ref")

find_zig() {
    if [ -n "${ZIG:-}" ]; then
        echo "$ZIG"
    elif command -v zig >/dev/null 2>&1; then
        command -v zig
    else
        ls -d "$HOME"/.local/zig/*/zig 2>/dev/null | sort | tail -n 1
    fi
}

ZIG_BIN=$(find_zig)
if [ -z "$ZIG_BIN" ] || [ ! -x "$ZIG_BIN" ]; then
    echo "[!] zig $REQUIRED_ZIG not found. Set ZIG, or install it to ~/.local/zig/."
    exit 1
fi
if [ "$("$ZIG_BIN" version)" != "$REQUIRED_ZIG" ]; then
    echo "[!] $ZIG_BIN is zig $("$ZIG_BIN" version); need $REQUIRED_ZIG."
    exit 1
fi
export PATH="$(dirname "$ZIG_BIN"):$PATH"

inputs_hash() {
    {
        echo "$GHOSTTY_REF"
        zig version
        find "$VENDOR_DIR/Patches" "$VENDOR_DIR/Script" -type f ! -name '*.pyc' | LC_ALL=C sort | xargs shasum -a 256
    } | shasum -a 256 | cut -d' ' -f1
}

STAMP=$(inputs_hash)
if [ "${GHOSTTY_FORCE_BUILD:-0}" != 1 ] && [ -d "$OUTPUT" ] && [ -f "$STAMP_FILE" ] \
    && [ "$(<"$STAMP_FILE")" = "$STAMP" ]; then
    echo "[*] GhosttyKit.xcframework is up to date ($GHOSTTY_REF)"
    exit 0
fi

if [ -n "${GHOSTTY_SOURCE:-}" ]; then
    SOURCE_DIR=$GHOSTTY_SOURCE
    if [ "$(git -C "$SOURCE_DIR" rev-parse HEAD)" != "$GHOSTTY_REF" ]; then
        echo "[!] $SOURCE_DIR is not at $GHOSTTY_REF"
        exit 1
    fi
else
    SOURCE_DIR="$CACHE_DIR/ghostty"
    if [ ! -d "$SOURCE_DIR/.git" ]; then
        mkdir -p "$CACHE_DIR"
        git clone --no-checkout https://github.com/ghostty-org/ghostty "$SOURCE_DIR"
    fi
    if ! git -C "$SOURCE_DIR" cat-file -e "$GHOSTTY_REF^{commit}" 2>/dev/null; then
        git -C "$SOURCE_DIR" fetch --tags --force origin
    fi
    git -C "$SOURCE_DIR" checkout --force --detach "$GHOSTTY_REF"
    git -C "$SOURCE_DIR" clean -fdx -e zig-out -e .zig-cache
fi

rm -f "$STAMP_FILE"
rm -rf "$OUTPUT"
(
    cd "$VENDOR_DIR"
    BUILD_CACHE_ROOT="$CACHE_DIR/ghostty-build" ./Script/build.sh --source "$SOURCE_DIR" --output "$OUTPUT"
)
printf "%s" "$STAMP" > "$STAMP_FILE"
echo "[*] built $OUTPUT"
