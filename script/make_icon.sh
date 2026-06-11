#!/usr/bin/env bash
set -euo pipefail

APP_NAME="DownieLite"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ASSETS_DIR="$ROOT_DIR/Assets"
DIST_DIR="$ROOT_DIR/dist"
ICONSET_DIR="$DIST_DIR/$APP_NAME.iconset"
PNG_SOURCE_PATH="$ASSETS_DIR/AppIcon-1024.png"
SVG_PATH="$ASSETS_DIR/AppIcon.svg"
PNG_PATH="$DIST_DIR/AppIcon-1024.png"
ICNS_PATH="$DIST_DIR/$APP_NAME.icns"

mkdir -p "$DIST_DIR"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

if [[ -f "$PNG_SOURCE_PATH" ]]; then
  cp "$PNG_SOURCE_PATH" "$PNG_PATH"
elif [[ -f "$SVG_PATH" ]]; then
  /usr/bin/qlmanage -t -s 1024 -o "$DIST_DIR" "$SVG_PATH" >/dev/null
  mv "$DIST_DIR/AppIcon.svg.png" "$PNG_PATH"
else
  echo "No se encuentra ningun recurso base de icono en $ASSETS_DIR." >&2
  exit 1
fi

/usr/bin/sips -z 16 16     "$PNG_PATH" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
/usr/bin/sips -z 32 32     "$PNG_PATH" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
/usr/bin/sips -z 32 32     "$PNG_PATH" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
/usr/bin/sips -z 64 64     "$PNG_PATH" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
/usr/bin/sips -z 128 128   "$PNG_PATH" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
/usr/bin/sips -z 256 256   "$PNG_PATH" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
/usr/bin/sips -z 256 256   "$PNG_PATH" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
/usr/bin/sips -z 512 512   "$PNG_PATH" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
/usr/bin/sips -z 512 512   "$PNG_PATH" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
cp "$PNG_PATH" "$ICONSET_DIR/icon_512x512@2x.png"

/usr/bin/iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"
echo "$ICNS_PATH"
