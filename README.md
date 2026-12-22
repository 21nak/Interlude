<p align="center"><img src="src/assets/Icon.png" alt="间奏应用图标" width="100"></p>
<h1 align="center">间奏 · Interlude</h1>
<p align="center"><strong>工作有节奏，休息有间奏。</strong><br>住在 macOS 菜单栏和 Windows 系统托盘里的工位微练计时器。</p>
<p align="center">
  <a href="https://github.com/IdleGoethe/Interlude/releases/latest"><strong>下载最新版</strong></a> ·
  <a href="CHANGELOG.md">版本与升级说明</a> ·
  <a href="docs/RELEASING.md">构建与发布</a> ·
  <a href="LICENSE">MIT 开源协议</a>
</p>

专注 25 分钟后，间奏会留给你完整的 5 分钟休息。比如第一轮，先用 3 秒准备，看向远处 20 秒，接下来的 **4 分 37 秒** 可以去倒杯水。回来后，再开始下一轮专注。

<p align="center">
  <img src="docs/images/foot.jpg" width="49%" alt="工位勾脚：跟着节拍和光条做动作">
  <img src="docs/images/rest.jpg" width="49%" alt="训练结束后进入自由休息，显示本轮剩余时间">
</p>

## 第一次使用

从[最新发布页](https://github.com/IdleGoethe/Interlude/releases/latest)的 **Assets** 下载对应的安装包和 `SHA256SUMS`。无需登录 GitHub，不用安装 Node.js。`X.Y.Z` 代表发布页上的版本号。

| 系统 | 选择哪个文件 | 如何安装和打开 |
| --- | --- | --- |
| Windows 10 / 11 x64 | `Interlude-X.Y.Z-Windows-x64.exe` | 运行安装程序，从开始菜单打开「间奏」。点任务栏右下角的心电波图标，找不到时展开隐藏图标。需要 .NET Framework 4.8 和新版 [WebView2 运行时](https://developer.microsoft.com/microsoft-edge/webview2/)。 |
| macOS 14+（Apple 芯片 / Intel） | `Interlude-X.Y.Z-Universal.dmg` | 将间奏拖到「应用程序」，推出映像后打开。点屏幕上方菜单栏的心电波图标，不占用程序坞。 |

如果 Windows `0.2.0` 安装器在首次安装时提示「请先退出间奏」，请关闭旧安装器，从[最新发布页](https://github.com/IdleGoethe/Interlude/releases/latest)下载 `0.2.1` 或更高版本。覆盖安装时若提示文件被占用，退出托盘中的间奏后点「重试」。

<details><summary>校验下载、签名和卸载说明</summary>

- **Windows**：在下载目录打开 PowerShell，运行 `Get-FileHash .\Interlude-X.Y.Z-Windows-x64.exe -Algorithm SHA256`，核对结果与 `SHA256SUMS` 中 EXE 一行一致。安装包未经 Authenticode 签名，系统可能提示未知发布者。卸载前先退出，再到「设置 → 应用」卸载；设置保留在 `%LOCALAPPDATA%\Interlude\Data`。
- **macOS**：在下载目录执行 `shasum -a 256 --ignore-missing -c SHA256SUMS`，确认下载的 DMG 显示 `OK`。目前采用临时签名，未经 Apple 公证。首次打开可参考 [macOS 安装说明](docs/安装说明.txt)。
- 来源不明、文件损坏、校验失败或系统提示恶意软件时，请停止安装。不要关闭系统安全功能。

</details>

点「立即休息」或直接选一个动作。按 `Esc` 可随时返回桌面。关闭面板后仍会计时，右键图标可暂停或退出；要在登录时自动运行，打开面板底部的「开机自启」。全屏遮罩不会锁定系统账户，离开工位仍请使用系统锁屏。

## 设置你的节奏

<p align="center">
  <img src="docs/images/panel.png" width="32%" alt="菜单栏面板：专注倒计时和五项微练">
  <img src="docs/images/quiet.png" width="32%" alt="免打扰：会议、无操作和手动暂停">
  <img src="docs/images/reminders.png" width="32%" alt="自定义提醒：内容、间隔、开关与音量">
</p>

| 想做什么 | 在哪里设置 |
| --- | --- |
| 改成每 45 分钟休息 3 分钟 | 齿轮 → 计时。专注可设 1–120 分钟，休息总时长 1–60 分钟，包含准备、跟练和自由休息。 |
| 换一张休息背景 | 自由休息时点击底部的风景按钮，不重置倒计时。50 张 4K 照片均可离线使用，按本地时间自动切换：清晨 05:00 起（13 张）、午后 12:00 起（13 张）、傍晚 17:00 起（12 张）、夜间 20:00 起（12 张）。每组随机播完一轮再重复。 |
| 给手头的事收尾 | 齿轮 → 计时。可提前 5、10、15 或 30 秒预告。「拒绝后推迟」可填 1–60 分钟，默认 5 分钟。 |
| 只在上班时提醒 | 齿轮 → 工作时段。可只选周一到周五；跨午夜时按开始日计算。时段外仍能手动跟练。 |
| 只轮换喜欢的动作 | 齿轮 → 训练。至少保留一项。节拍与结束音跟随系统输出音量，支持试听与静音。 |
| 在右下角跟练 | 齿轮 → 训练 → 右下角小窗 → 完成。默认关闭。只想切换本轮，可点训练画面右上角的「小窗」或「全屏」，窗口有焦点时也可按 `P`。 |
| 查看本周练过什么 | 点击「今日休息」。仅保留最近 7 天完整播放的训练，可关闭记录或清空。 |

### 临时推迟，或调整这一轮

<p><img src="docs/images/notice.png" width="344" alt="休息预告：拒绝并推迟 5 分钟"></p>

**只想多用几分钟？** 在预告弹窗里点击「拒绝 · 推迟 5 分钟」，从点击时起重新倒计时 5 分钟，到点前还会预告。再次拒绝仍按同样时长推迟，不改变以后每轮的专注目标。休息画面的「推迟」使用同一设置。

**想改专注目标？** 在「设置 → 计时」输入新时长，输入框旁会预览结果。比如原定 60 分钟：

- 已专注 20 分钟，改成 50 分钟，继续倒计时 **30 分钟**。暂停、离席和会议期间不计入已专注时间。
- 已专注 50 分钟，改成 30 分钟，新目标已经达到。先显示完整预告，再直接开始新一轮 **30 分钟专注**。正常计时到点仍然进入休息。

<details><summary>查看计时设置示例</summary>
<p><img src="docs/images/timer.png" width="356" alt="目标改为 50 分钟，预览还剩 30 分钟；拒绝后推迟 5 分钟"></p>
</details>

### 五项工位微练

| 动作 | 怎么跟练 | 节奏 |
| --- | --- | --- |
| 远眺放松 | 看向约 6 米外的物体，听到结束铃再看回屏幕 | 20 秒，可关闭呼吸引导 |
| 工位勾脚 | 脚跟贴地，光条落线时勾起脚尖 | 常规 100 拍，休息仅 1 分钟时为 50 拍；速度可选 60%、75%、100% |
| 盆底轻提 | 轻提 3 秒、放松 2 秒，保持自然呼吸 | 2 组，共 10 次 |
| 轻耸双肩 | 坐直，手臂自然下垂，轻轻耸肩再放松 | 默认 3 次，可选 2–6 次 |
| 手指开合 | 手腕放松，跟随画面张开、收拢手指 | 默认 3 次，可选 2–6 次 |

休息时按 `空格` 暂停或继续，`M` 切换训练声音，`N` 在剩余时间足够时换练，`Esc` 提前结束。换练不会重置休息时间。训练只作日常活动提示，不检测实际动作，也不替代医疗建议；感到不适请停止。

**到点后等你回来。** 倒计时归零后，壁纸会保留并显示「休息结束」。如果开启了声音，结束音只响一次。在任意屏幕移动鼠标、点击、滚动或按任意键，所有休息画面就会一起收起，下一轮专注从这时开始。右下角小窗也一样，不必把鼠标移进小窗。手动暂停的专注仍保持暂停。

<details><summary>查看休息结束画面</summary>
<p><img src="docs/images/rest-return.jpg" width="720" alt="休息结束后保留壁纸，移动鼠标或按任意键返回"></p>
</details>

### 开会、离席和投屏

- **会议中自动暂停**：在「免打扰」中开启。钉钉、飞书和腾讯会议静音入会时，结合进程、窗口布局和音频活动推断；macOS 还会参考阻止显示器休眠的状态。确认和恢复可能需要几秒。版本差异、网页会议或未连接音频可能导致误判或漏判，重要演示建议手动免打扰。
- **离席自动暂停**：默认连续 5 分钟没有输入时暂停，可改为 1、3、10、15 分钟或关闭。自动暂停期间，专注和自定义提醒都保留剩余时间；会议和离席条件都解除后才继续。
- **手动控制**：普通暂停只停专注。如果连喝水提醒也不想收到，选择「免打扰」15、30、60、120 分钟或直到手动继续。
- **多屏**使用鼠标所在的屏幕跟练，其他屏幕同步显示倒计时。进入全屏自由休息后，每块扩展屏显示不同的风景照，优先选用同一时段的照片。点跟练屏上的风景按钮即可一起换图。切到小窗后，其他屏幕恢复正常；切回全屏会恢复壁纸，不重置倒计时。识别到镜像投屏时不弹出休息或提醒。普通窗口共享不等于镜像投屏。

<p><img src="docs/images/rest-displays.jpg" width="100%" alt="三屏自由休息预览：跟练屏和两块扩展屏显示不同的午后风景，同步倒计时 03:58"></p>

### 喝水和其他小提醒

<p><img src="docs/images/reminder.png" width="344" alt="带有流动心电波的喝水提醒示例"></p>

默认每 40 分钟提醒喝水。点面板右下角「提醒」可添加、停用或删除提醒，每条独立计时，最多 6 条，每条 1–24 字、间隔 1–720 分钟。点击「试一下」预览心电波和提示音。提醒音效及音量独立于训练静音开关。

## 检查更新

检查更新**无需登录 GitHub，也无需安装 GitHub CLI**。从 `0.2.0` 起，两个平台使用同一个版本号和发布页，分别检查对应安装包。如果旧版提示需要登录，直接从[最新发布页](https://github.com/IdleGoethe/Interlude/releases/latest)手动升级一次即可。

**0.2.3 及以前只提示更新。** 请先手动安装一次包含自动安装功能的版本。新版沿用原自动检查开关（默认开启），首次启动和此后每 24 小时检查 GitHub 正式版。关闭应用时不检查，下次启动或从睡眠唤醒时会检查是否到期。

- **现在检查**：右键菜单栏或托盘的心电波图标 →「检查更新…」。也可打开面板右上角的「?」→「软件更新」，查看版本、上次检查时间和结果。
- **发现新版**：后台下载本平台安装包，按内置公钥验证发布签名并核对大小和 SHA-256。下载完成后关闭面板，间奏会避开训练、自由休息、预告、投屏和已识别的会议，自动安装并在后台重启。可点「有新版」查看状态。更新签名不等于 Apple 公证或 Windows Authenticode 签名。
- **安装位置**：macOS 需位于可写的 `/Applications` 或 `~/Applications`，Windows 需使用默认的当前用户安装路径。校验失败不会运行安装包，权限不足时请手动安装。
- **关闭自动更新**：在右键菜单或「软件更新」中关闭「自动检查并安装更新」。尚未安装的更新会取消，仍可手动检查并打开发布页。
- **检查失败**时仍可点击「打开发布页」，之前已发现的新版入口也会保留。开启自动检查后，网络异常或附件不完整会在一小时后重试。
- **遇到限流**时，面板会显示可重试时间。未收到有效恢复时间时，连续限流依次等待 5、10、20、40、60 分钟，之后每次等待 60 分钟。重启或重新打开自动检查不会跳过等待。正常手动检查间隔至少 60 秒。

<details><summary>查看软件更新面板</summary>
<p><img src="docs/images/updates.png" width="356" alt="软件更新面板：当前版本、自动检查开关、上次检查时间和手动检查"></p>
</details>

升级前先看[各版本的安装与升级说明](CHANGELOG.md)，右键图标退出，备份当前应用，再安装新版本。偏好、提醒和训练记录仅保留在各自的电脑上，不跨设备同步。

## 隐私

间奏在本机运行，无需注册。偏好、提醒和训练记录存放在本机。离席检测只使用距离上次输入的时间；会议判断不录音、不截屏，不依赖窗口标题、聊天内容或日历授权。

从 `0.2.2` 起，检查更新通过 HTTPS 匿名读取 [latest.json](https://github.com/IdleGoethe/Interlude/releases/latest/download/latest.json)，不占用 GitHub REST API 匿名配额。旧版如遇限流，可从最新发布页手动升级一次。应用不使用 GitHub 令牌或浏览器登录信息，不上传设置、提醒、训练记录或会议状态。关闭自动检查后，仅在手动检查时查询。

## 从源码运行

| 目录 | 内容 |
| --- | --- |
| [src/macos](src/macos) | Swift 原生窗口、菜单栏、活动检测和应用配置 |
| [src/windows](src/windows) | C#、WinForms、WebView2、系统托盘、活动检测与安装程序 |
| [src/web](src/web) | 计时逻辑、设置面板、训练画面与音效 |
| [src/assets](src/assets) | 应用图标 |
| [scripts](scripts) | 通用构建、提示音生成、版本校验和打包 |
| [tests](tests) | Playwright 回归场景、Swift 更新检查和 Windows 桌面自检 |
| [docs](docs) | 安装说明、发布流程和功能截图 |

**Windows**：使用 PowerShell 7、VS 2022 Build Tools（MSBuild、Roslyn、.NET Framework 4.8 目标包）、WebView2 和 NSIS 3。在仓库根目录执行 `pwsh -File scripts/windows.ps1`，从 `dist` 获取安装包。WebView2 SDK 固定版本并校验 SHA-256。安装测试见 [Windows 工作流](.github/workflows/windows.yml)。

**macOS**：需要 macOS 14+、带 Swift 6 的 Xcode 命令行工具、Node.js 22+ 和 npm。在有图形会话的 Mac 上执行：

```bash
npm ci
npx playwright install chromium
npm test
npm run build
dist/间奏.app/Contents/MacOS/Interlude --verify
open dist/间奏.app
```

`npm test` 离线验证界面、计时、节拍、提醒、本地存储与版本判断。`--verify` 使用临时数据检查原生菜单栏、WebKit 通信和模拟多屏、会议状态，不会注册登录项或联网。`bash scripts/test-updates.sh --live` 另行验证匿名检查能否读取线上版本。维护者使用 `npm run release` 汇总同一提交的双端安装包和校验文件，不会自动上传。详见[发布流程](docs/RELEASING.md)。

## 开源协议

间奏采用 [MIT License](LICENSE)。你可以使用、修改、分发和商用。分发软件副本或其中的实质性部分时，请保留版权和许可声明。软件按原样提供，不附带任何担保。

Windows 包随附 Microsoft WebView2 SDK 的再分发组件及其 `WebView2-LICENSE.txt` 和 `WebView2-NOTICE.txt`，这些组件遵循各自的许可。

自由休息的[风景照片及来源](src/web/scenery/CREDITS.txt)遵循 [Unsplash License](https://unsplash.com/license)，不适用代码的 MIT 许可。
