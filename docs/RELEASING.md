# 间奏发布流程

[`src/macos/Info.plist`](../src/macos/Info.plist) 是应用版本的唯一来源，[CHANGELOG.md](../CHANGELOG.md) 是用户升级说明和 GitHub Release 正文的共同来源。每次发版只写一份说明，发布后不要移动标签或替换同版本的安装包。

## 开发时

- 每项影响用户的改动随代码写入 `## 未发布`，说明「有什么变化、谁会受影响、需要做什么」。涉及默认值、权限、数据格式和系统要求时写出原值与新值。
- 操作入口或画面改变时，同步修改 [README](../README.md)、[安装说明](安装说明.txt) 和相关截图。截图使用示例数据，避免包含私人提醒或其他应用窗口。
- 纯内部调整不必单独列版本。修复用补丁版本，新增功能用次版本；不兼容变更单独说明升级和回退要求。

## 准备版本

1. 更新 `src/macos/Info.plist` 的 `CFBundleShortVersionString`（`X.Y.Z`）和递增的 `CFBundleVersion`（整数）。不要更改应用标识。
2. 将未发布条目整理到下方新版本，保留空的「未发布」。最近版本在前，历史记录保留。按以下结构将占位文字换成实际说明：

```markdown
## 未发布

## [X.Y.Z] - YYYY-MM-DD

### 本版变化

新增、改进与修复，优先描述用户可观察的结果。

### 安装与升级

系统和芯片要求、下载文件、签名状态、如何从上一版升级、设置与记录是否保留、回退条件。

### 已知限制

未覆盖的系统、设备或使用场景，以及用户可以采取的替代做法。
```

3. 在计划标记的干净提交上，按 [README](../README.md) 安装开发依赖。运行下列命令，确认应用版本、发布说明和安装包匹配：

```bash
version=$(plutil -extract CFBundleShortVersionString raw src/macos/Info.plist)
tag="v$version"
image="Interlude-$version-Universal.dmg"
npm run release
(cd dist && shasum -a 256 -c SHA256SUMS)
cat dist/RELEASE.md
```

打包时 `scripts/notes.cjs` 会阻止未整理的变更、版本不匹配、当前版本重复、日期错误或缺少必填小节的发布。`scripts/release.sh` 会构建双架构应用，验证签名，运行原生自检与打包后页面测试，再生成和校验 DMG。失败时停止，不要上传 `dist` 中上次生成的文件。

4. 实机检查：挂载 DMG，核对应用、安装说明和 Applications 快捷方式。打开面板，试一次训练转自由休息、快捷键、喝水提醒和暂停恢复。从第二版起另测上一版升级与设置保留。模拟检测不能替代静音会议、Intel 真机或重启登录测试，未验证的范围写入说明。

## 发布与复核

核对 `gh auth status`、`git remote -v`、`git status -sb`，确认目标仓库、可见性和提交。确认本地与远端均没有同名标签或 Release。仅在确定发布后执行：

```bash
git tag -a "$tag" -m "间奏 · Interlude $version"
git push --atomic origin main "refs/tags/$tag"
gh release create "$tag" "dist/$image" dist/SHA256SUMS \
  --latest --verify-tag --title "间奏 · Interlude $version" --notes-file dist/RELEASE.md
gh release view "$tag" --json url,isDraft,isPrerelease,assets
bash scripts/test-updates.sh --live
```

`gh` 只用于维护者发布。应用和 `--live` 测试匿名访问 GitHub `releases/latest`，不应依赖维护者凭据。确认线上检查返回本次 `vX.Y.Z`，且 `Interlude-X.Y.Z-Universal.dmg` 和 `SHA256SUMS` 都已上传、非空。草稿、预发布和缺文件的版本不会提示用户安装。若变更仓库或文件命名，需同步评估已安装客户端的兼容性。

从 GitHub 重新下载并验证，不只检查本地文件：

```bash
review=$(mktemp -d)
gh release download "$tag" --dir "$review" -p "$image" -p SHA256SUMS
(cd "$review" && shasum -a 256 -c SHA256SUMS)
cmp "dist/$image" "$review/$image"
```

确认指向正确提交、下载链接可用、正文和日志一致。若发布中断，先查看远端标签和附件再决定下一步。已发布版本若有问题，用新补丁版本更正，在「安装与升级」说明上一版的处理方法。
