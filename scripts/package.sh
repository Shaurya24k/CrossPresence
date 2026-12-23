#!/bin/sh
# Builds dist/CrossPresence.dmg for a release.
# The window layout is stored in app/dmg/DS_Store. To change it, run with --layout
# (Finder opens the window and saves the new positions).
set -e
cd "$(dirname "$0")/.."
VOL=/Volumes/CrossPresence
[ ! -e "$VOL" ] || { echo "Eject the mounted CrossPresence disk first." >&2; exit 1; }
sh app/build.sh
rm -rf dist && mkdir -p dist
# Finder records where the image was built inside the layout file, so build it somewhere without a user name.
WORK=$(mktemp -d /tmp/crosspresence.XXXXXX)
hdiutil create -quiet -size 30m -fs HFS+ -volname CrossPresence "$WORK/rw.dmg"
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$VOL" "$WORK/rw.dmg"
trap 'hdiutil detach -quiet -force "$VOL" 2>/dev/null || true; rm -rf "$WORK"' EXIT
cp -R build/CrossPresence.app "$VOL/"
ln -s /Applications "$VOL/Applications"
mkdir "$VOL/.background"
cp app/dmg/background.tiff "$VOL/.background/"
cp build/CrossPresence.app/Contents/Resources/AppIcon.icns "$VOL/.VolumeIcon.icns"
SetFile -a C "$VOL"

if [ "$1" = "--layout" ]; then
    osascript <<'A'
tell application "Finder"
    tell disk "CrossPresence"
        open
        set w to container window
        set current view of w to icon view
        set toolbar visible of w to false
        set statusbar visible of w to false
        set pathbar visible of w to false
        set bounds of w to {200, 140, 860, 588}
        set o to icon view options of w
        set arrangement of o to not arranged
        set icon size of o to 112
        set text size of o to 13
        set background picture of o to file ".background:background.tiff"
        set position of item "CrossPresence.app" to {175, 205}
        set position of item "Applications" to {485, 205}
        update without registering applications
        delay 2
        close
    end tell
end tell
A
    sync; sleep 1
    cp "$VOL/.DS_Store" app/dmg/DS_Store
    if LC_ALL=C tr -d '\000' < app/dmg/DS_Store | LC_ALL=C grep -aqi "$(id -un)"; then
        echo "The layout file contains your user name; not using it." >&2; rm app/dmg/DS_Store; exit 1
    fi
else
    cp app/dmg/DS_Store "$VOL/.DS_Store"
fi
rm -rf "$VOL/.fseventsd" "$VOL/.Trashes"
sync
hdiutil detach -quiet "$VOL" || { sleep 2; hdiutil detach -quiet -force "$VOL"; }
hdiutil convert -quiet "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o dist/CrossPresence.dmg
shasum -a 256 dist/CrossPresence.dmg
