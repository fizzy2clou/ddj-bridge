#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$PWD/dist/DDJ Bridge OSC.app"
BIN="$APP/Contents/MacOS"
RES="$APP/Contents/Resources"
mkdir -p "$BIN" "$RES"
echo 'Compiling DDJ Bridge for macOS...'
swiftc -parse-as-library -O -framework SwiftUI -framework AppKit -o "$BIN/DDJBridge" DDJBridge.swift
cp Resources/ddj_bridge_worker.py "$RES/ddj_bridge_worker.py"
cp Resources/osc_needle.py "$RES/osc_needle.py"
cp Resources/AppIcon.icns "$RES/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>DDJ Bridge OSC</string>
<key>CFBundleDisplayName</key><string>DDJ Bridge OSC</string>
<key>CFBundleIdentifier</key><string>com.ddjbridge.osc.experimental</string>
<key>CFBundleExecutable</key><string>DDJBridge</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1.2</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
echo "Built: $APP"
echo 'Run: open "dist/DDJ Bridge OSC.app"'
