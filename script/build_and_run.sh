#!/usr/bin/env bash
set -euo pipefail

MODE="${1:---bundle}"
APP_NAME="DownieLite"
BUNDLE_ID="dev.local.DownieLite"
MIN_SYSTEM_VERSION="14.0"
SIGNING_IDENTITY="${COPYPASTE_SIGN_IDENTITY:-CopyPaste Local Code Signing}"
ARM64_TRIPLE="arm64-apple-macosx${MIN_SYSTEM_VERSION}"
X86_64_TRIPLE="x86_64-apple-macosx${MIN_SYSTEM_VERSION}"
APP_VERSION="0.1.0"
BUILD_STAMP="$(/bin/date '+%Y%m%d-%H%M%S')"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
ICON_NAME="AppIcon"
ICON_PATH="$DIST_DIR/$APP_NAME.icns"
ARM64_BUILD_DIR="${TMPDIR:-/tmp}/downielite-build-arm64"
X86_64_BUILD_DIR="${TMPDIR:-/tmp}/downielite-build-x86_64"
ARM64_BINARY="$DIST_DIR/$APP_NAME-arm64"
X86_64_BINARY="$DIST_DIR/$APP_NAME-x86_64"
UNIVERSAL_BINARY="$DIST_DIR/$APP_NAME-universal"
SWIFT_CACHE_DIR="${TMPDIR:-/tmp}/downielite-swift-cache"
CLANG_CACHE_DIR="${TMPDIR:-/tmp}/downielite-clang-cache"
IDENTITY_SCRIPT="$ROOT_DIR/script/create_local_signing_identity.sh"

cd "$ROOT_DIR"
pkill -x "$APP_NAME" >/dev/null 2>&1 || true
mkdir -p "$SWIFT_CACHE_DIR" "$CLANG_CACHE_DIR" "$DIST_DIR"
export SWIFTPM_MODULECACHE_OVERRIDE="$SWIFT_CACHE_DIR"
export CLANG_MODULE_CACHE_PATH="$CLANG_CACHE_DIR"

build_binary() {
  local triple="$1"
  local scratch_path="$2"
  swift build --scratch-path "$scratch_path" --triple "$triple" >&2
  local bin_path
  bin_path="$(swift build --scratch-path "$scratch_path" --triple "$triple" --show-bin-path)"
  echo "$bin_path/$APP_NAME"
}

cp "$(build_binary "$ARM64_TRIPLE" "$ARM64_BUILD_DIR")" "$ARM64_BINARY"
cp "$(build_binary "$X86_64_TRIPLE" "$X86_64_BUILD_DIR")" "$X86_64_BINARY"
/usr/bin/lipo -create -output "$UNIVERSAL_BINARY" "$ARM64_BINARY" "$X86_64_BINARY"
"$ROOT_DIR/script/make_icon.sh" >/dev/null

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$UNIVERSAL_BINARY" "$APP_BINARY"
cp "$ICON_PATH" "$APP_RESOURCES/$ICON_NAME.icns"
chmod +x "$APP_BINARY"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>$ICON_NAME</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_STAMP</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

open_app() {
  /usr/bin/open "$APP_BUNDLE"
}

sign_app() {
  local signing_value=""

  if signing_value="$(resolve_sign_identity)"; then
    /usr/bin/codesign \
      --force \
      --deep \
      --options runtime \
      --sign "$signing_value" \
      "$APP_BUNDLE"
  else
    /usr/bin/codesign \
      --force \
      --deep \
      --sign - \
      "$APP_BUNDLE"
  fi

  /usr/bin/xattr -dr com.apple.quarantine "$APP_BUNDLE" 2>/dev/null || true
}

verify_signature() {
  /usr/bin/codesign --verify --deep --strict "$APP_BUNDLE"
}

verify_universal_binary() {
  /usr/bin/lipo "$APP_BINARY" -verify_arch arm64 x86_64
}

identity_exists() {
  /usr/bin/security find-identity -v -p codesigning 2>/dev/null | /usr/bin/grep -F "\"$SIGNING_IDENTITY\"" >/dev/null
}

resolve_sign_identity() {
  if identity_exists; then
    echo "$SIGNING_IDENTITY"
    return 0
  fi

  if [[ -x "$IDENTITY_SCRIPT" ]] && "$IDENTITY_SCRIPT" >/dev/null 2>&1 && identity_exists; then
    echo "$SIGNING_IDENTITY"
    return 0
  fi

  return 1
}

case "$MODE" in
  run)
    sign_app
    open_app
    ;;
  --bundle|bundle)
    sign_app
    verify_signature
    verify_universal_binary
    echo "$APP_BUNDLE"
    ;;
  --debug|debug)
    sign_app
    lldb -- "$APP_BINARY"
    ;;
  --verify|verify)
    sign_app
    verify_signature
    verify_universal_binary
    open_app
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--bundle|--debug|--verify]" >&2
    exit 2
    ;;
esac
