#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
output="$PWD/dist"
mkdir -p "$output"
work=$(mktemp -d "$output/.build.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
bundle="$work/间奏.app"
resources="$bundle/Contents/Resources"
binary="$bundle/Contents/MacOS/Interlude"
mkdir -p "$bundle/Contents/MacOS" "$resources"
plutil -lint src/macos/Info.plist
cp src/macos/Info.plist "$bundle/Contents/"
cp LICENSE src/web/app.js src/web/index.html "$resources/"
cp -R src/web/scenery "$resources/"
node scripts/chime.cjs "$resources/Chime.wav"
minimum=$(plutil -extract LSMinimumSystemVersion raw src/macos/Info.plist)
for arch in arm64 x86_64; do
    swiftc -O -parse-as-library -target "${arch}-apple-macosx${minimum}" src/macos/*.swift -o "$work/$arch"
done
lipo -create "$work/arm64" "$work/x86_64" -output "$binary"
lipo "$binary" -verify_arch arm64
lipo "$binary" -verify_arch x86_64
icons="$work/AppIcon.iconset"
mkdir -p "$icons"
for size in 16 32 128 256 512; do
    sips -Z "$size" src/assets/Icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
    sips -Z "$((size*2))" src/assets/Icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$resources/AppIcon.icns"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict --all-architectures "$bundle"
if [[ -e "$output/间奏.app" ]]; then
    mv "$output/间奏.app" "$work/previous.app"
fi
mv "$bundle" "$output/间奏.app"
echo "Built $output/间奏.app ($(lipo -archs "$output/间奏.app/Contents/MacOS/Interlude"))"
