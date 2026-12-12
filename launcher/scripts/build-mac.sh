#!/bin/bash
# Builds the macOS app (Apple silicon + Intel in one), signs it ad hoc, and packs
# PB-Studios-macOS.zip (used by "Update and restart") and PB-Studios-macOS.dmg (for the website).
set -euo pipefail
cd "$(dirname "$0")/.."
npx electron-builder --mac --universal --publish never
APP="$(ls -d dist/mac-universal/*.app | head -1)"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
rm -f dist/PB-Studios-macOS.zip dist/PB-Studios-macOS.dmg
ditto -c -k --sequesterRsrc --keepParent "$APP" dist/PB-Studios-macOS.zip
STAGE="$(mktemp -d)"
ditto "$APP" "$STAGE/PB Studios.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "PB Studios" -srcfolder "$STAGE" -ov -format UDZO dist/PB-Studios-macOS.dmg >/dev/null
rm -rf "$STAGE"
ls -lh dist/PB-Studios-macOS.*
