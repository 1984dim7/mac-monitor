#!/bin/zsh
# Builds Monitor.app (Apple Silicon, menu bar only).
#   ./scripts/build-app.sh            build to build/Monitor.app
#   ./scripts/build-app.sh --install  also copy to ~/Applications and relaunch
#   ./scripts/build-app.sh --zip      also create build/Monitor-<version>.zip for a release
# VERSION=1.2.3 overrides the version written to Info.plist.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-0.3.1}"
BUNDLE_ID="${BUNDLE_ID:-io.github.1984dim7.monitor}"

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Monitor"
APP=build/Monitor.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Monitor"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Monitor</string>
  <key>CFBundleDisplayName</key><string>Monitor</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>Monitor</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST
# Ad-hoc signature: enough to run locally. Distribution without warnings needs a
# Developer ID certificate + notarization (see README).
codesign --force --sign - "$APP"
echo "Built $APP ($VERSION)"

case "${1:-}" in
  --install)
    DEST="$HOME/Applications/Monitor.app"
    mkdir -p "$HOME/Applications"
    pkill -x Monitor || true
    rm -rf "$DEST"
    cp -R "$APP" "$DEST"
    open "$DEST"
    echo "Installed $DEST"
    ;;
  --zip)
    ZIP="build/Monitor-${VERSION}.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    echo "Packed $ZIP"
    ;;
esac
