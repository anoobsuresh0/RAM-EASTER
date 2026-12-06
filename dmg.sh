#!/bin/bash
# Builds the app and packs it into "build/RAM Eater.dmg": an installer window with a
# background that tells the user to drag the app onto the Applications shortcut.
# Finder lays the window out, so macOS may ask once to let the terminal control Finder.
set -euo pipefail
cd "$(dirname "$0")"

VOLUME="RAM Eater"
DMG="build/RAM Eater.dmg"
MOUNT="/Volumes/$VOLUME"

if [ -e "$MOUNT" ]; then
    echo "Eject the \"$VOLUME\" disk first, then run this again." >&2
    exit 1
fi

./build.sh

WORK="$(mktemp -d)"
trap 'hdiutil detach "$MOUNT" -quiet 2>/dev/null || true; rm -rf "$WORK"' EXIT

STAGE="$WORK/stage"
mkdir -p "$STAGE/.background"
cp -R "build/RAM Eater.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

# One TIFF holding the normal and the Retina version of the background.
swift make-dmg-background.swift "$WORK/background.png" 1
swift make-dmg-background.swift "$WORK/background@2x.png" 2
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" \
    -out "$STAGE/.background/background.tiff" 2>/dev/null

# A writable image first: Finder stores the window layout inside it.
hdiutil create -volname "$VOLUME" -srcfolder "$STAGE" -fs HFS+ -format UDRW \
    -size 20m -quiet "$WORK/layout.dmg"
hdiutil attach "$WORK/layout.dmg" -noautoopen -quiet

osascript <<SCRIPT
tell application "Finder"
    tell disk "$VOLUME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        -- 660 x 400 content area plus the 28 pt title bar.
        set bounds of container window to {200, 120, 860, 548}
        set options to icon view options of container window
        set arrangement of options to not arranged
        set icon size of options to 128
        set text size of options to 13
        set background picture of options to file ".background:background.tiff"
        set position of item "RAM Eater.app" of container window to {165, 185}
        set position of item "Applications" of container window to {495, 185}
        update without registering applications
        delay 1
        close
    end tell
end tell
SCRIPT

# Wait until Finder has written the layout to the disk.
for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -s "$MOUNT/.DS_Store" ] && break
    sleep 1
done
[ -s "$MOUNT/.DS_Store" ] || { echo "Finder did not save the window layout." >&2; exit 1; }
rm -rf "$MOUNT/.fseventsd"
sync
hdiutil detach "$MOUNT" -quiet

rm -f "$DMG"
hdiutil convert "$WORK/layout.dmg" -format UDZO -imagekey zlib-level=9 -quiet -o "$DMG"

echo "Built $DMG"
