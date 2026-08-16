#!/bin/bash
#
# build.sh — Build the "DeepSeek Harness" macOS desktop app from source.
#
# Usage:
#   ./scripts/build.sh [--arch arm64|x86_64|universal] [--out <dir>]
#
#   --arch   Target architecture(s). Default: universal (Intel + Apple Silicon).
#   --out    Output directory for the .app bundle. Default: ./build
#
# Requirements:
#   - macOS with Command Line Tools (provides swiftc, iconutil, codesign)
#   - No Node.js / dsh needed to build — only to run the app.
#
set -euo pipefail

ARCH="${ARCH:-universal}"
OUT_DIR="${OUT_DIR:-$(pwd)/build}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch) ARCH="$2"; shift 2 ;;
    --out)  OUT_DIR="$2"; shift 2 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

case "$ARCH" in
  universal|arm64|x86_64) ;;
  *) echo "invalid --arch '$ARCH' (use arm64, x86_64, or universal)" >&2; exit 2 ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="DeepSeek Harness"
EXEC_NAME="DeepSeekHarness"
APP_VERSION="0.1.0"
MIN_MACOS="13.0"

APP_DIR="$OUT_DIR/$APP_NAME.app"
WORK="$(mktemp -d /tmp/dsh-build.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

command -v swiftc  >/dev/null || { echo "错误：需要 swiftc（请先安装 Xcode 命令行工具：xcode-select --install）" >&2; exit 1; }
command -v iconutil >/dev/null || { echo "错误：需要 iconutil" >&2; exit 1; }
command -v codesign >/dev/null || { echo "错误：需要 codesign" >&2; exit 1; }

echo "==> 生成应用图标"
ICON_DIR="$ROOT_DIR/app/icon"
(cd "$ICON_DIR" && swift makeicon.swift >/dev/null && iconutil -c icns AppIcon.iconset -o "$WORK/AppIcon.icns")

echo "==> 编译 Swift [arch=$ARCH]"
mkdir -p "$WORK/bins"
if [[ "$ARCH" == "universal" ]]; then
  for A in arm64 x86_64; do
    swiftc -O -target "${A}-apple-macosx${MIN_MACOS}" \
      -framework Cocoa -framework WebKit \
      -o "$WORK/bins/$EXEC_NAME.$A" "$ROOT_DIR/app/src/main.swift"
  done
  lipo -create "$WORK/bins/$EXEC_NAME.arm64" "$WORK/bins/$EXEC_NAME.x86_64" \
    -output "$WORK/$EXEC_NAME"
else
  swiftc -O -target "${ARCH}-apple-macosx${MIN_MACOS}" \
    -framework Cocoa -framework WebKit \
    -o "$WORK/$EXEC_NAME" "$ROOT_DIR/app/src/main.swift"
fi

echo "==> 组装 App Bundle"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$WORK/$EXEC_NAME" "$APP_DIR/Contents/MacOS/$EXEC_NAME"
cp "$WORK/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
cp "$ROOT_DIR/app/Info.plist" "$APP_DIR/Contents/Info.plist"

# Inject the version / min-OS into the Info.plist.
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$APP_DIR/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $APP_VERSION" "$APP_DIR/Contents/Info.plist" 2>/dev/null || true

echo "==> 临时签名（ad-hoc，本地可用）"
codesign --force --deep --sign - "$APP_DIR"

echo
echo "构建完成: $APP_DIR"
echo "架构: $ARCH  版本: $APP_VERSION"
