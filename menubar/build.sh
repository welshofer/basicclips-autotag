#!/bin/zsh
# Builds "BasicClips Autotag.app" into ~/Applications and (re)launches it.
set -e
HERE="${0:A:h}"; PROJECT="${HERE:h}"
APP="$HOME/Applications/BasicClips Autotag.app"
BUILD="$HERE/build/BasicClips Autotag.app"
rm -rf "$BUILD"; mkdir -p "$BUILD/Contents/MacOS"
xcrun swiftc -O -swift-version 5 -target arm64-apple-macos26 "$HERE/main.swift" -o "$BUILD/Contents/MacOS/BasicClipsAutotag"
cat > "$BUILD/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.basicclips-autotag.menubar</string>
  <key>CFBundleName</key><string>BasicClips Autotag</string>
  <key>CFBundleExecutable</key><string>BasicClipsAutotag</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSAppleEventsUsageDescription</key><string>Opens Terminal so you can enter your API key.</string>
  <key>AutotagDir</key><string>$PROJECT</string>
</dict></plist>
PLIST
IDENTITY="$(security find-identity -v -p codesigning | awk -F\" '/Apple Development/{print $2; exit}')"
codesign --force --sign "${IDENTITY:--}" "$BUILD" >/dev/null && echo "Signed with: ${IDENTITY:-ad-hoc}"
pkill -x BasicClipsAutotag 2>/dev/null || true
mkdir -p "$HOME/Applications"; rm -rf "$APP"; cp -R "$BUILD" "$APP"
open "$APP"
echo "Built and launched: $APP"
