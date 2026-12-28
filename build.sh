#!/bin/sh
# Builds "build/ACK05 Remote.app". Needs the Xcode Command Line Tools and nothing else.
set -e; cd "$(dirname "$0")"
xcode-select -p >/dev/null 2>&1 || { echo "Install the Command Line Tools first: xcode-select --install"; exit 1; }
A="build/ACK05 Remote.app"; rm -rf "$A"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
swiftc -swift-version 5 -O src/Core.swift src/main.swift -o "$A/Contents/MacOS/ACK05Remote"
cp assets/icon.icns assets/menubar.png buttons.json LICENSE "$A/Contents/Resources/"
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.ack05.remote</string>
<key>CFBundleName</key><string>ACK05 Remote</string>
<key>CFBundleExecutable</key><string>ACK05Remote</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSBluetoothAlwaysUsageDescription</key><string>To show the battery level of the remote. The buttons work without it.</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force --sign - "$A" 2>/dev/null
"$A/Contents/MacOS/ACK05Remote" --selftest
