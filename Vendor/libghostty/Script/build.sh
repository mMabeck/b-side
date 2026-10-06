#!/bin/bash

set -euo pipefail

cd "$(dirname "$0")/.."

usage() {
    echo "Usage: $0 --source <ghostty-checkout> --output <GhosttyKit.xcframework>"
}

SOURCE_DIR=
XCFRAMEWORK_PATH=

while [ $# -gt 0 ]; do
    case "$1" in
        --source)
            SOURCE_DIR="$2"
            shift 2
            ;;
        --output)
            XCFRAMEWORK_PATH="$2"
            shift 2
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            echo "[!] unknown argument: $1"
            usage
            exit 1
            ;;
    esac
done

if [ -z "$SOURCE_DIR" ] || [ -z "$XCFRAMEWORK_PATH" ]; then
    usage
    exit 1
fi

if ! command -v zig >/dev/null 2>&1; then
    echo "[!] Zig not found. Install it and try again."
    exit 1
fi

ARTIFACTS_DIR="${BUILD_CACHE_ROOT:-$(pwd)/build/cache}/artifacts"
rm -rf "$ARTIFACTS_DIR"
mkdir -p "$ARTIFACTS_DIR"

echo "[*] zig version: $(zig version)"
echo "[*] Ghostty source: $SOURCE_DIR"

./Script/build-platform.sh "$SOURCE_DIR" macos "$ARTIFACTS_DIR"
./Script/merge-xcframework.sh "$ARTIFACTS_DIR" "$XCFRAMEWORK_PATH"

echo "[*] xcframework: $XCFRAMEWORK_PATH"
