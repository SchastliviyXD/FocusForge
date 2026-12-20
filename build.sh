#!/bin/zsh
# Builds FocusForge.app (universal: Apple Silicon + Intel) next to this script.
#   ./build.sh            build only
#   ./build.sh --install  build and copy to /Applications
#   ./build.sh --release  build and zip to dist/FocusForge-<version>.zip
set -euo pipefail
cd "$(dirname "$0")"

VERSION="0.1.1"
APP=FocusForge.app
BUILD=.build
rm -rf "$APP" "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD"

for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" \
    -framework AppKit -framework SwiftUI \
    Sources/*.swift -o "$BUILD/FocusForge-$arch"
done
lipo -create "$BUILD/FocusForge-arm64" "$BUILD/FocusForge-x86_64" -output "$APP/Contents/MacOS/FocusForge"

cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/icons "$APP/Contents/Resources/icons"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.schastliviyxd.focusforge</string>
  <key>CFBundleName</key><string>FocusForge</string>
  <key>CFBundleDisplayName</key><string>FocusForge</string>
  <key>CFBundleExecutable</key><string>FocusForge</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
  <key>NSAppleEventsUsageDescription</key><string>FocusForge reads the current browser tab to block distracting websites during focus.</string>
</dict></plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $(pwd)/$APP"

case "${1:-}" in
  --install)
    pkill -x FocusForge || true
    rm -rf "/Applications/$APP"
    cp -R "$APP" /Applications/
    echo "Installed /Applications/$APP"
    ;;
  --release)
    mkdir -p dist
    ZIP="dist/FocusForge-$VERSION.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    shasum -a 256 "$ZIP"
    echo "Release zip: $(pwd)/$ZIP"
    ;;
esac
