#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo=IdleGoethe/Interlude
version=$(plutil -extract CFBundleShortVersionString raw src/macos/Info.plist)
tag="v$version"
mac="Interlude-$version-Universal.dmg"
windows="Interlude-$version-Windows-x64.exe"
commit=$(git rev-parse HEAD)
[[ $(git branch --show-current) == main && -z $(git status --porcelain) ]] || { echo '请从干净的 main 发布。' >&2; exit 1; }
[[ $(cat dist/.release-commit) == "$commit" ]] || { echo '本地构建与当前提交不一致，请重新执行 npm run release。' >&2; exit 1; }
node scripts/notes.cjs "$version" | cmp - dist/RELEASE.md
(cd dist && test -s "$mac" && test -s "$windows" && shasum -a 256 "$mac" "$windows" | cmp - SHA256SUMS)
node scripts/manifest.cjs "$version" dist | cmp - dist/latest.json
origin=$(git remote get-url --push origin)
[[ $origin == "git@github.com:$repo.git" || $origin == "https://github.com/$repo.git" ]] || { echo '远端仓库不匹配。' >&2; exit 1; }
[[ $(gh api --hostname github.com "repos/$repo/commits/main" --jq .sha) == "$commit" ]] || { echo '请先同步远端 main。' >&2; exit 1; }
refs=$(git ls-remote origin "refs/tags/$tag")
releases=$(gh api --hostname github.com "repos/$repo/releases" --paginate --jq ".[]|select(.tag_name==\"$tag\")|.id")
[[ -z $refs && -z $releases && -z $(git tag --list "$tag") ]] || { echo '该版本已有标签或 Release，需先检查发布状态。' >&2; exit 1; }
git tag -a "$tag" "$commit" -m "间奏 · Interlude $version"
git push origin "refs/tags/$tag"
gh release create "$tag" "dist/$mac" "dist/$windows" dist/SHA256SUMS dist/latest.json --repo "github.com/$repo" \
  --latest --verify-tag --title "间奏 · Interlude $version" --notes-file dist/RELEASE.md
gh api --hostname github.com "repos/$repo/releases/latest" | node scripts/verify-release.cjs "$version"
