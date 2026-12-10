#!/bin/bash
# Builds Beans.app (universal: Apple Silicon + Intel) into build/. Run on a Mac
# with the Xcode Command Line Tools installed (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Beans.app
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for arch in arm64 x86_64; do
    echo "compiling $arch..."
    swiftc -O -target "$arch-apple-macos11.0" -o "build/Beans-$arch" Sources/*.swift
done
lipo -create -output "$APP/Contents/MacOS/Beans" build/Beans-arm64 build/Beans-x86_64
cp Info.plist "$APP/Contents/Info.plist"

echo "drawing the icon..."
ICONSET=build/Beans.iconset
mkdir -p "$ICONSET"
HOST_BIN="build/Beans-$(uname -m)"
for s in 16 32 128 256 512; do
    "$HOST_BIN" --render-icon "$ICONSET/icon_${s}x${s}.png" "$s"
    "$HOST_BIN" --render-icon "$ICONSET/icon_${s}x${s}@2x.png" "$((s * 2))"
done
iconutil -c icns -o "$APP/Contents/Resources/Beans.icns" "$ICONSET"

codesign --force --deep --sign - "$APP"
(cd build && ditto -c -k --keepParent Beans.app Beans.zip)
echo "done: build/Beans.app and build/Beans.zip"
