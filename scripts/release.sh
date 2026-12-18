#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw src/macos/Info.plist)
name="Interlude-$version-Universal.dmg"
windows="Interlude-$version-Windows-x64.exe"
commit=$(git rev-parse HEAD)
if [[ -n $(git status --porcelain) ]]; then echo '请先提交变更，在干净的工作区打包。' >&2; exit 1; fi
output="$PWD/dist"
mkdir -p "$output"
work=$(mktemp -d "$output/.release.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
node scripts/notes.cjs "$version" > "$work/RELEASE.md"
bash scripts/windows-artifact.sh "$commit" "$work" "$windows"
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
(cd "$work" && shasum -a 256 "$name" "$windows" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
node scripts/manifest.cjs "$version" "$work" > "$work/latest.json"
bash scripts/test-updates.sh --manifest "$work/latest.json" "$version"
[[ $(git rev-parse HEAD) == "$commit" && -z $(git status --porcelain) ]] || { echo '打包期间工作区发生变化，已停止。' >&2; exit 1; }
echo "$commit" > "$work/.release-commit"
mv "$work/$name" "$work/$windows" "$work/SHA256SUMS" "$work/latest.json" "$work/RELEASE.md" "$work/.release-commit" "$output/"
echo "Ready: $name, $windows, SHA256SUMS, latest.json, RELEASE.md (local only)"
