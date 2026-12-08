#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="ClipVault"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
MODE="${1:-}"

if [[ "$MODE" == "--release" ]]; then
  UNIVERSAL=1
fi

BUILD_ARGS=(-c release)
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  BUILD_ARGS+=(--arch arm64 --arch x86_64)
fi

plutil -lint "$ROOT/Resources/Info.plist" >/dev/null

echo "› Building $APP_NAME $VERSION (release)…"
swift build "${BUILD_ARGS[@]}"
BIN_PATH="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)/$APP_NAME"

echo "› Assembling app bundle…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH" "$APP/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
xattr -cr "$APP" >/dev/null 2>&1 || true

# Default to ad-hoc signing so contributors never accidentally sign a personal
# project with an employer's Apple Development certificate. Set CODESIGN_IDENTITY
# explicitly if you have your own certificate.
IDENTITY="${CODESIGN_IDENTITY:--}"

echo "› Signing with hardened runtime: $IDENTITY"
codesign --force --options runtime --sign "$IDENTITY" "$APP" >/dev/null
codesign --verify --strict --verbose=2 "$APP" >/dev/null

echo "› Binary architectures: $(lipo -info "$APP/Contents/MacOS/$APP_NAME" | sed 's/.*are: //')"
if [[ "$IDENTITY" == "-" ]]; then
  echo "  Signed ad-hoc (no Apple identity). Release users must verify the checksum."
fi
echo "✓ Built $APP"

if [[ "$MODE" == "--release" ]]; then
  ZIP="$DIST/${APP_NAME}-${VERSION}-macOS-universal.zip"
  rm -f "$ZIP" "$ZIP.sha256"
  ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"
  (cd "$DIST" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")
  echo "✓ Release archive: $ZIP"
  echo "✓ Checksum: $ZIP.sha256"
  echo "  Note: ad-hoc signed unless CODESIGN_IDENTITY is set; not notarized."
elif [[ "$MODE" == "--install" ]]; then
  echo "› Installing to /Applications…"
  rm -rf "/Applications/$APP_NAME.app"
  ditto "$APP" "/Applications/$APP_NAME.app"
  echo "✓ Installed /Applications/$APP_NAME.app"
  echo "  Open it from Applications or run: open -a $APP_NAME"
else
  echo "  Run it with: open \"$APP\""
fi
