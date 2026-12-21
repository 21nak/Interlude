# 间奏发布流程

从 `0.2.0` 起，每个正式版本同时发布 macOS Universal DMG、Windows x64 EXE 和一份 `SHA256SUMS`。从 `0.2.2` 起还包括 `latest.json`。不单发、不复用旧安装包。两端版本号都取自 [`src/macos/Info.plist`](../src/macos/Info.plist)，[CHANGELOG.md](../CHANGELOG.md) 是用户升级说明和 GitHub Release 正文的共同来源。发布后不要移动标签或替换同版本的安装包。

## 开发时

- 每项影响用户的改动随代码写入 `## 未发布`，说明「有什么变化、谁会受影响、需要做什么」。涉及默认值、权限、数据格式和系统要求时写出原值与新值。
- 操作入口或画面改变时，同步修改 [README](../README.md)、[安装说明](安装说明.txt) 和相关截图。截图使用示例数据，避免包含私人提醒或其他应用窗口。
- 纯内部调整不必单独列版本。修复用补丁版本，新增功能用次版本；不兼容变更单独说明升级和回退要求。

## 准备版本

正式发布需使用原更新签名私钥 `~/.config/interlude/update-signing.pem`（RSA-3072，PKCS#8，权限 600）。维护者应离线加密备份，不上传到仓库、CI、安装包或 Release。仅在可信本机、审核过的代码上执行打包和发布脚本。更换电脑先安全恢复同一密钥；丢失密钥后不能直接换公钥让已安装客户端信任新版，需要手动升级或先用旧密钥签发过渡版本。

`scripts/manifest.cjs` 核对两端内置公钥，为每个附件签署 UTF-8 `Interlude/v1\n文件名\n字节数\n小写SHA256`（LF 分隔，末尾无换行；RSA PKCS#1 v1.5 / SHA-256，Base64）。`npm run release` 会验证签名并隔离演练 DMG 替换和回退。首次从 0.2.3 升级仍需手动安装，请在发布说明中注明旧开关现在会自动安装并重启。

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

3. 按 [README](../README.md) 安装开发依赖，确认 `npm test` 通过，提交并推送到 `main`。每次推送自动触发 [Windows desktop](../.github/workflows/windows.yml)。Windows Server 2022 运行器会编译 x64 应用、制作当前用户安装包，验证存在同名运行标记时仍可首次安装、主程序被占用时阻止覆盖与卸载、解除占用后能重装，再比对文件、用 WebView2 跑 `--verify`、卸载。任一步失败都不上传安装包。工作流只有读取仓库权限，不发布 Release。

4. 在 Mac 上检查 `gh auth status`、`git remote -v`、`git status -sb`，核对仓库、账号和可见性。`gh` 只用于维护者构建及发布，用户端不需要。等待同一提交的 Windows 构建通过，再在干净工作区执行：

```bash
version=$(plutil -extract CFBundleShortVersionString raw src/macos/Info.plist)
tag="v$version"
image="Interlude-$version-Universal.dmg"
windows="Interlude-$version-Windows-x64.exe"
gh run list --workflow windows.yml --commit "$(git rev-parse HEAD)" --limit 1
npm run release
(cd dist && shasum -a 256 -c SHA256SUMS)
cat dist/RELEASE.md
```

`scripts/notes.cjs` 阻止未整理的变更、版本不匹配、版本重复、日期错误或缺少必填小节的发布。`scripts/windows-artifact.sh` 只读取当前提交在 `main` 的成功构建，校验 GitHub 制品 SHA-256、唯一文件名及 EXE 文件头。制品保留 14 天，过期可从 Actions 手动重跑当前提交。`scripts/release.sh` 在 Mac 上构建双架构应用，验证签名，运行原生自检与打包后页面测试，校验 DMG，并生成包含两个文件的 `SHA256SUMS`。失败时停止，不要上传 `dist` 中上次生成的文件。

5. 实机检查：挂载 DMG，核对应用、安装说明和 Applications 快捷方式。Windows 检查开始菜单、托盘、升级及卸载。两端都要检查训练转自由休息、快捷键、喝水提醒、暂停恢复和升级保留设置。模拟检测和云端运行器不能替代 Windows 10/11、静音会议、混合 DPI 多屏、Intel Mac 或重启登录实测。未验证的范围写入说明。

## 发布与复核

确认本地与远端均没有同名标签或 Release，核对 `dist/RELEASE.md` 和待公开文件，仅在确定发布后执行：

```bash
npm run publish:release
gh release view "$tag" --json url,isDraft,isPrerelease,assets
bash scripts/test-updates.sh --live
```

`scripts/manifest.cjs` 根据本次安装包和校验文件生成 `latest.json`，记录正式版标签、附件名称、大小和 SHA-256。`scripts/publish.sh` 核对干净 `main`、远端提交、构建提交、正文、两端哈希和重新生成的清单，创建标签并通过一次 `gh release create` 发布四个附件。`scripts/verify-release.cjs` 比对线上 Latest、正文、四个附件的名称、大小和摘要。用户端通过 `releases/latest/download/latest.json` 检查版本，仅对清单中包含本平台安装包和 `SHA256SUMS` 的正式版提示更新。

从 GitHub 重新下载并验证，不只检查本地文件：

```bash
review=$(mktemp -d)
gh release download "$tag" --dir "$review" -p "$image" -p "$windows" -p SHA256SUMS
(cd "$review" && shasum -a 256 -c SHA256SUMS)
cmp "dist/$image" "$review/$image"
cmp "dist/$windows" "$review/$windows"
cmp dist/SHA256SUMS "$review/SHA256SUMS"
curl -fsSL https://github.com/IdleGoethe/Interlude/releases/latest/download/latest.json | cmp - dist/latest.json
```

确认指向正确提交、下载链接可用、正文和日志一致。若发布中断，先查看远端标签和附件再决定下一步。已发布版本若有问题，用新补丁版本更正，在「安装与升级」说明上一版的处理方法。
