#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="$PROJECT_ROOT/.build/Precision Mapping.app"
CONTENTS_PATH="$APP_PATH/Contents"
MACOS_PATH="$CONTENTS_PATH/MacOS"
BUILD_CACHE_PATH="$PROJECT_ROOT/.build/local-cache"

cd "$PROJECT_ROOT"
mkdir -p "$BUILD_CACHE_PATH/clang" "$BUILD_CACHE_PATH/swiftpm"
export CLANG_MODULE_CACHE_PATH="$BUILD_CACHE_PATH/clang"
export SWIFTPM_MODULECACHE_OVERRIDE="$BUILD_CACHE_PATH/swiftpm"
swift build -c release --disable-sandbox

mkdir -p "$MACOS_PATH"
cp "$PROJECT_ROOT/.build/release/wacom-map" "$MACOS_PATH/wacom-map"
cp "$PROJECT_ROOT/AppResources/Selector-Info.plist" "$CONTENTS_PATH/Info.plist"
/usr/bin/codesign --force --sign - "$APP_PATH"

echo "$APP_PATH"
