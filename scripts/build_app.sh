#!/bin/bash
# Builds LumiMax and packages it as a self-contained .app in dist/
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="LumiMax"
DIST="dist"
APP="$DIST/$APP_NAME.app"

echo "Compilando…"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/$APP_NAME"
if [ ! -f "$BIN" ]; then
  echo "No se encontró el binario en $BIN" >&2
  exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
  cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "Listo: $(pwd)/$APP"
