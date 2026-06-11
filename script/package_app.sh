#!/usr/bin/env bash
set -euo pipefail

APP_NAME="${APP_NAME:-DownieLite}"
SIGN_IDENTITY="${COPYPASTE_SIGN_IDENTITY:-CopyPaste Local Code Signing}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
ZIP_PATH="$DIST_DIR/$APP_NAME.zip"
DMG_PATH="$DIST_DIR/$APP_NAME.dmg"
STAGING_DIR="$DIST_DIR/dmg-staging"
IDENTITY_SCRIPT="$ROOT_DIR/script/create_local_signing_identity.sh"

cd "$ROOT_DIR"
if [[ ! -d "$APP_BUNDLE" ]]; then
  "$ROOT_DIR/script/build_and_run.sh" --bundle >/dev/null
fi

identity_exists() {
  /usr/bin/security find-identity -v -p codesigning 2>/dev/null | /usr/bin/grep -F "\"$SIGN_IDENTITY\"" >/dev/null
}

resolve_sign_identity() {
  if identity_exists; then
    echo "$SIGN_IDENTITY"
    return 0
  fi

  if [[ -x "$IDENTITY_SCRIPT" ]] && "$IDENTITY_SCRIPT" >/dev/null 2>&1 && identity_exists; then
    echo "$SIGN_IDENTITY"
    return 0
  fi

  return 1
}

sign_app() {
  local signing_value="${1:-}"

  if [[ -n "$signing_value" ]]; then
    /usr/bin/codesign --force --deep --options runtime --sign "$signing_value" "$APP_BUNDLE"
  else
    /usr/bin/codesign --force --deep --sign - "$APP_BUNDLE"
  fi
}

sign_dmg() {
  local signing_value="${1:-}"

  if [[ -n "$signing_value" ]]; then
    /usr/bin/codesign --force --sign "$signing_value" "$DMG_PATH"
  else
    /usr/bin/codesign --force --sign - "$DMG_PATH"
  fi
}

create_zip() {
  rm -f "$ZIP_PATH"
  /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
}

create_dmg() {
  rm -rf "$STAGING_DIR"
  mkdir -p "$STAGING_DIR"
  cp -R "$APP_BUNDLE" "$STAGING_DIR/$APP_NAME.app"
  ln -s /Applications "$STAGING_DIR/Applications"
  rm -f "$DMG_PATH"

  /usr/bin/hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null

  rm -rf "$STAGING_DIR"
}

SIGNING_VALUE=""
if SIGNING_VALUE="$(resolve_sign_identity)"; then
  echo "Usando identidad local: $SIGNING_VALUE"
else
  echo "No hay identidad local valida. Se usara firma ad-hoc." >&2
fi

sign_app "$SIGNING_VALUE"
/usr/bin/xattr -dr com.apple.quarantine "$APP_BUNDLE" 2>/dev/null || true
create_zip
create_dmg
sign_dmg "$SIGNING_VALUE"

echo "$APP_BUNDLE"
echo "$ZIP_PATH"
echo "$DMG_PATH"
