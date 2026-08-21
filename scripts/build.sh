#!/usr/bin/env bash
# Builds KeepAwake.app from source. No privileges required.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="KeepAwake"
BUNDLE_ID="com.imabee.keepawake"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"

echo "==> swift build -c release"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"

echo "==> assembling $APP_NAME.app"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

echo "==> ad-hoc codesign"
codesign --force --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"

echo "==> built $APP_BUNDLE"
echo "    next: scripts/install.sh (installs to /Applications, sets up login item + sudoers rule)"
