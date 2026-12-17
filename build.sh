#!/bin/zsh
set -e
cd "$(dirname "$0")"
APP="UsageBar.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -sdk /Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk -o "$APP/Contents/MacOS/UsageBar" Sources/*.swift
cp Resources/*.svg "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>UsageBar</string>
<key>CFBundleIdentifier</key><string>local.usagebar</string>
<key>CFBundleExecutable</key><string>UsageBar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$APP"
echo "Built $APP"
