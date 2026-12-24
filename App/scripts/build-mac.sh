#!/bin/bash
# Builds the macOS app (Apple silicon + Intel in one) and packs PB-Studios-macOS.zip
# (used by "Update and restart") and PB-Studios-macOS.dmg (for the website).
#
# Signed and notarized when these are set (GitHub secrets in .github/workflows/app.yml):
#   CSC_LINK, CSC_KEY_PASSWORD          Developer ID Application certificate (.p12, base64) and its password
#   APPLE_API_KEY_BASE64                App Store Connect API key (.p8 file, base64)
#   APPLE_API_KEY_ID, APPLE_API_ISSUER  its Key ID and Issuer ID
# Without them the app is signed ad hoc, and macOS asks people to allow it the first time.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf dist/mac-universal dist/PB-Studios-macOS.zip dist/PB-Studios-macOS.dmg

if [ -n "${CSC_LINK:-}" ]; then
  echo "Signing with a Developer ID certificate"
  # Put the certificate in a keychain of our own so it can sign both the app and the disk image.
  WORK="$(mktemp -d)"; KC="$WORK/pb.keychain-db"; KCPW="$(uuidgen)"
  printf '%s' "$CSC_LINK" | base64 --decode > "$WORK/cert.p12"
  security create-keychain -p "$KCPW" "$KC"
  security set-keychain-settings -lut 21600 "$KC"
  security unlock-keychain -p "$KCPW" "$KC"
  security import "$WORK/cert.p12" -k "$KC" -P "${CSC_KEY_PASSWORD:-}" -T /usr/bin/codesign -T /usr/bin/security
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KCPW" "$KC" >/dev/null
  security list-keychains -d user -s "$KC" $(security list-keychains -d user | tr -d '"')
  rm -f "$WORK/cert.p12"
  IDENTITY="$(security find-identity -v -p codesigning "$KC" | sed -n 's/.*"\(Developer ID Application:.*\)"/\1/p' | head -1)"
  [ -n "$IDENTITY" ] || { echo "No Developer ID Application certificate in CSC_LINK"; exit 1; }
  echo "Identity: $IDENTITY"
  env -u CSC_LINK -u CSC_KEY_PASSWORD npx electron-builder --mac --universal --publish never \
    -c.mac.identity="${IDENTITY#Developer ID Application: }"
  APP="$(ls -d dist/mac-universal/*.app | head -1)"
  codesign --verify --deep --strict --verbose=2 "$APP"
else
  echo "No certificate: signing ad hoc"
  # The workflow passes CSC_LINK as an empty string when the secret is missing; electron-builder would read
  # that as a file path (the project folder) and fail, so drop both variables here.
  env -u CSC_LINK -u CSC_KEY_PASSWORD CSC_IDENTITY_AUTO_DISCOVERY=false npx electron-builder --mac --universal --publish never \
    -c.mac.hardenedRuntime=false
  APP="$(ls -d dist/mac-universal/*.app | head -1)"
  codesign --force --deep --sign - "$APP"
  codesign --verify --deep --strict "$APP"
  IDENTITY=""
fi

NOTARIZE=""
if [ -n "${CSC_LINK:-}" ] && [ -n "${APPLE_API_KEY_BASE64:-}" ] && [ -n "${APPLE_API_KEY_ID:-}" ] && [ -n "${APPLE_API_ISSUER:-}" ]; then
  KEY="$(mktemp -d)/AuthKey.p8"
  printf '%s' "$APPLE_API_KEY_BASE64" | base64 --decode > "$KEY"
  NOTARIZE=1
  notarize() {
    xcrun notarytool submit "$1" --key "$KEY" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER" --wait --timeout 30m
  }
  echo "Sending the app to Apple for notarization"
  ditto -c -k --sequesterRsrc --keepParent "$APP" dist/notarize.zip
  notarize dist/notarize.zip
  rm -f dist/notarize.zip
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
  spctl --assess --type execute --verbose=2 "$APP"
fi

ditto -c -k --sequesterRsrc --keepParent "$APP" dist/PB-Studios-macOS.zip

STAGE="$(mktemp -d)"
ditto "$APP" "$STAGE/PB Studios.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "PB Studios" -srcfolder "$STAGE" -ov -format UDZO dist/PB-Studios-macOS.dmg >/dev/null
rm -rf "$STAGE"

if [ -n "$NOTARIZE" ]; then
  codesign --force --timestamp --sign "$IDENTITY" dist/PB-Studios-macOS.dmg
  echo "Sending the disk image to Apple for notarization"
  notarize dist/PB-Studios-macOS.dmg
  xcrun stapler staple dist/PB-Studios-macOS.dmg
  rm -f "$KEY"
fi
[ -n "${KC:-}" ] && security delete-keychain "$KC" || true

ls -lh dist/PB-Studios-macOS.*
