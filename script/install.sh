#!/usr/bin/env bash
set -euo pipefail

APP_NAME="Runtime Radar"
APP_EXECUTABLE="RuntimeRadarMenu"
REPO="${RUNTIME_RADAR_REPO:-omribz156/RuntimeRadar}"
ZIP_URL="${RUNTIME_RADAR_ZIP_URL:-https://github.com/$REPO/releases/latest/download/RuntimeRadar.zip}"
INSTALL_DIR="${RUNTIME_RADAR_INSTALL_DIR:-$HOME/Applications}"
APP_PATH="$INSTALL_DIR/$APP_NAME.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "Downloading Runtime Radar..."
curl -fsSL "$ZIP_URL" -o "$TMP_DIR/RuntimeRadar.zip"

ditto -x -k "$TMP_DIR/RuntimeRadar.zip" "$TMP_DIR"

FOUND_APP="$(find "$TMP_DIR" -maxdepth 2 -name "$APP_NAME.app" -type d | head -1)"
if [ -z "$FOUND_APP" ]; then
  echo "Could not find $APP_NAME.app in downloaded archive." >&2
  exit 1
fi

mkdir -p "$INSTALL_DIR"
pkill -x "$APP_EXECUTABLE" >/dev/null 2>&1 || true
rm -rf "$APP_PATH"
cp -R "$FOUND_APP" "$APP_PATH"

xattr -dr com.apple.quarantine "$APP_PATH" 2>/dev/null || true
if ! codesign --verify --deep --strict "$APP_PATH" >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_PATH" >/dev/null
fi

"$LSREGISTER" -f "$APP_PATH" >/dev/null
/usr/bin/open -n "$APP_PATH"

echo "Installed $APP_PATH"
