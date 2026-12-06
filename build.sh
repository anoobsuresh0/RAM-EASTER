#!/bin/bash
# Builds "build/RAM Eater.app". Needs only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/RAM Eater.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Universal binary: runs on Apple silicon and Intel Macs.
for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" \
        Sources/*.swift -o "build/RAMEater-$arch"
done
lipo -create build/RAMEater-arm64 build/RAMEater-x86_64 -output "$APP/Contents/MacOS/RAMEater"
rm build/RAMEater-arm64 build/RAMEater-x86_64
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"

echo "Built $APP"
