#!/bin/sh
# Builds CrossPresence.app into build/. Needs only the Xcode Command Line Tools.
set -e
cd "$(dirname "$0")/.."
APP=build/CrossPresence.app
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset
# Universal (Apple silicon and Intel), macOS 13 or newer.
for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target $arch-apple-macosx13.0 app/main.swift app/picker.swift app/detector.swift app/matcher.swift -o build/$arch &
done
wait
lipo -create build/arm64 build/x86_64 -output "$APP/Contents/MacOS/CrossPresence"
rm build/arm64 build/x86_64
swiftc -swift-version 5 app/icon.swift -o build/icon && build/icon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE "$APP/Contents/Resources/"
gunzip -c games-seed.json.gz > "$APP/Contents/Resources/games-seed.json"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.crosspresence</string>
<key>CFBundleName</key><string>CrossPresence</string>
<key>CFBundleExecutable</key><string>CrossPresence</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$APP"
rm -rf build/AppIcon.iconset build/icon
echo "Built $APP"
