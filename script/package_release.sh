#!/usr/bin/env bash
set -euo pipefail

APP_NAME="Runtime Radar"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
VERSION="${VERSION:-0.1.0}"
VERSIONED_ZIP="$DIST_DIR/RuntimeRadar-$VERSION.zip"
LATEST_ZIP="$DIST_DIR/RuntimeRadar.zip"
CHECKSUM_FILE="$DIST_DIR/RuntimeRadar-$VERSION.sha256"

cd "$ROOT_DIR"

"$ROOT_DIR/script/build_and_run.sh" --bundle

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

rm -f "$VERSIONED_ZIP" "$LATEST_ZIP" "$CHECKSUM_FILE"
ditto -c -k --keepParent "$APP_BUNDLE" "$VERSIONED_ZIP"
cp "$VERSIONED_ZIP" "$LATEST_ZIP"
shasum -a 256 "$VERSIONED_ZIP" >"$CHECKSUM_FILE"
rm -rf "$APP_BUNDLE"

echo "Packaged $VERSIONED_ZIP"
echo "Packaged $LATEST_ZIP"
echo "Checksum $CHECKSUM_FILE"
