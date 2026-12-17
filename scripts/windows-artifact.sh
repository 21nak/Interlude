#!/bin/bash
set -euo pipefail
commit=${1:?missing commit}
work=${2:?missing staging directory}
name=${3:?missing installer name}
repo=IdleGoethe/Interlude
run=$(gh api --hostname github.com "repos/$repo/actions/workflows/windows.yml/runs?branch=main&head_sha=$commit" \
  --jq '.workflow_runs | map(select(.event=="push" or .event=="workflow_dispatch")) | first | select(.conclusion=="success") | .id')
if [[ ! $run =~ ^[0-9]+$ ]]; then
    echo "未找到已通过的 Windows 构建：$commit。请先推送 main 并检查 Windows desktop 工作流。" >&2
    exit 1
fi
artifact=$(gh api --hostname github.com "repos/$repo/actions/runs/$run/artifacts" \
  --jq ".artifacts[] | select(.name==\"windows-$commit\" and .expired==false) | [.id,.digest] | @tsv")
IFS=$'\t' read -r identifier digest <<< "$artifact"
if [[ ! $identifier =~ ^[0-9]+$ || ! $digest =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo 'Windows 安装包已过期或缺少摘要，请重新运行构建。' >&2
    exit 1
fi
echo "Windows: https://github.com/$repo/actions/runs/$run"
gh api --hostname github.com "repos/$repo/actions/artifacts/$identifier/zip" > "$work/windows.zip"
[[ $(shasum -a 256 "$work/windows.zip" | cut -d ' ' -f 1) == "${digest#sha256:}" ]] || { echo 'Windows 构建摘要不匹配。' >&2; exit 1; }
[[ $(unzip -Z1 "$work/windows.zip") == "$name" ]] || { echo 'Windows 安装包名称或版本不匹配。' >&2; exit 1; }
unzip -p "$work/windows.zip" "$name" > "$work/$name"
[[ $(head -c 2 "$work/$name") == MZ ]] || { echo 'Windows 安装包格式错误。' >&2; exit 1; }
