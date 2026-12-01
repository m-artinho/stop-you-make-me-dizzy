#!/bin/bash
# Builds Dizzy.app. Pass "install" to copy it to ~/Applications and launch it.
set -euo pipefail
cd "$(dirname "$0")"

# Build outside iCloud Drive: it re-adds xattrs that codesign rejects.
BUILD_DIR="$HOME/Library/Caches/Dizzy-build"
APP="$BUILD_DIR/Dizzy.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
  Sources/*.swift -o "$APP/Contents/MacOS/Dizzy"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

xattr -cr "$APP"
codesign --force --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" = "install" ]; then
  pkill -x Dizzy 2>/dev/null && sleep 1 || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/Dizzy.app
  cp -R "$APP" ~/Applications/
  # Tell Launch Services and Spotlight about it right away.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ~/Applications/Dizzy.app
  mdimport ~/Applications/Dizzy.app 2>/dev/null || true
  open ~/Applications/Dizzy.app
  echo "Installed to ~/Applications and launched"
fi
