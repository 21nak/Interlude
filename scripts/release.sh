#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw src/macos/Info.plist)
name="Interlude-$version-Universal.dmg"
output="$PWD/dist"
mkdir -p "$output"
work=$(mktemp -d "$output/.release.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
node scripts/notes.cjs "$version" > "$work/RELEASE.md"
bash scripts/test-updates.sh
bash scripts/build.sh
app="$output/间奏.app"
"$app/Contents/MacOS/Interlude" --verify
node --check src/web/app.js
node tests/check.cjs "$app/Contents/Resources/index.html"
mkdir "$work/image"
ditto --noextattr --noacl "$app" "$work/image/间奏.app"
ln -s /Applications "$work/image/Applications"
cp docs/安装说明.txt "$work/image/安装说明.txt"
hdiutil create -volname "间奏 $version" -srcfolder "$work/image" -fs HFS+ -format UDZO "$work/$name"
hdiutil verify "$work/$name"
(cd "$work" && shasum -a 256 "$name" > SHA256SUMS)
mv "$work/$name" "$work/SHA256SUMS" "$work/RELEASE.md" "$output/"
echo "Ready: $name, SHA256SUMS, RELEASE.md (local only)"
