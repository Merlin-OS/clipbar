#!/bin/bash
# Fabrique build/ClipBar.app (Apple Silicon + Intel) et build/ClipBar-<version>.dmg.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
APP=build/ClipBar.app
DMG=build/ClipBar-$VERSION.dmg

# Un dossier de compilation par architecture : les deux peuvent tourner en même temps.
pids=()
for arch in arm64 x86_64; do
    swift build -c release --product ClipBar --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch" &
    pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done

rm -rf "$APP" "$DMG" build/dmg
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/dmg
lipo -create -output "$APP/Contents/MacOS/ClipBar" \
    .build/arm64/release/ClipBar .build/x86_64/release/ClipBar
# Retire les informations de débogage, qui contiennent les chemins du Mac de compilation.
strip -S "$APP/Contents/MacOS/ClipBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Signature locale (« ad hoc ») par défaut ; SIGN_IDENTITY="Developer ID Application: …" pour une vraie.
if [ -n "${SIGN_IDENTITY:-}" ]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
    codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"

cp -R "$APP" build/dmg/
ln -s /Applications build/dmg/Applications
hdiutil create -quiet -volname ClipBar -srcfolder build/dmg -fs HFS+ -format UDZO "$DMG"
rm -rf build/dmg
echo "$DMG"
