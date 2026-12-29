# 同播 · NativePlayBar

macOS 菜单栏实验。将选定应用的声音同时送往 Mac 内置扬声器和同一网络上的 HomePod。两个版本分开构建，不要同时取同一音源。

## 用 Codex 安装最新公开版

在要安装的 Mac 上，把这句话发给 Codex 即可。支持 macOS 15 及以上的 Apple 芯片和 Intel Mac，无需 Xcode 或 GitHub 账号。

```text
请按 https://github.com/othercat/native-airplay-bar 的 README，在这台 Mac 上下载、校验并安装最新版「同播」公开独立版（含公开预览版），启动后引导我设置音源和 AirPlay。需要系统授权时由我确认。
```

**给 Codex 的安装步骤**

1. 检查 macOS 版本、处理器和已有安装。已安装公开版时，优先用应用内「检查更新」，由 Sparkle 通过 GitHub Releases 获取签名差分包，无法增量更新时使用完整包。已是最新版就直接打开。发现个人版（`NPBPersonalUpdates=true`）、更高版本或身份不明的同名应用时，先询问用户，勿直接覆盖。
2. 首次安装时，读取[公开 Release 列表](https://api.github.com/repos/othercat/native-airplay-bar/releases?per_page=50)，排除草稿，**保留 Pre-release**。在带有 `appcast.xml` 的 `vX.Y.Z` 标签中，按主、次、修订号分别做数值比较，选择最高版本。不要写死版本或只查 `/releases/latest`，以免漏掉公开预览版。
3. 从该 Release 的附件下载 `NativePlayDirect-X.Y.Z.zip` 和 `SHA256SUMS`。只核对清单中与该 ZIP 文件名完全匹配的 SHA-256。缺少附件或校验失败就停止并报告。首次安装无需下载差分包、克隆仓库或编译源码。
4. 用 `ditto -x -k` 解压到临时目录，用 `codesign --verify --deep --strict` 检查 `NativePlayDirect.app`。确认版本与标签一致、应用标识为 `io.github.othercat.native-airplay-bar.direct` 且未启用个人更新通道。全部通过后安装到 `~/Applications/NativePlayDirect.app`，启动并报告版本、路径和菜单栏运行状态。
5. 当前公开预览版为临时签名，未经 Apple 公证。若系统阻止打开，引导用户在「系统设置 → 隐私与安全性」中自行确认。保留系统安全检查和隔离属性，不要重新签名。升级后可能需要重新授权。
6. 引导用户选择正在播放的音源并确认系统音频录制权限。原生 AirPlay 面板只选远端音箱，在同播主界面勾选「同时播放 Mac 内置扬声器」，首次从 0 ms 开始试听。手动选音箱无需辅助功能或麦克风。未经用户同意不要启用本机 MCP。

也可以[手动下载公开版](https://github.com/othercat/native-airplay-bar/releases)。以后点应用内「检查更新」即可。

## 项目与实机验证

**当前为技术验证版。** [“音乐”版](docs/results/TASK-01.md)和[独立版](docs/results/TASK-01-direct.md)都在一台 MacBook Pro 和一台 HomePod mini 上通过了双端听音确认。独立版使用网易云播放本地测试音时，用户确认零偏移下两端同拍。其他设备、网络或重连后的偏移可能不同。

[实机验收步骤](docs/tasks/TASK-01.md) · [Codex 开工说明](docs/prompts/CODEX-TASK-01.md) · [自动化测试](https://github.com/othercat/native-airplay-bar/actions/workflows/verify.yml)

## 独立版

[预览版下载](https://github.com/othercat/native-airplay-bar/releases) · [MCP 接入与工具清单](docs/MCP.md) · [发布与差分更新](docs/release.md)

预览包为临时签名、未公证的通用应用。发布包包含 Sparkle，点击「检查更新」后通过 GitHub 获取最新版本。以下基础开发构建不下载依赖，也不包含更新组件。

在本仓库根目录使用 macOS 15 以上和 Xcode 命令行工具。

```bash
bash build-direct.sh --test
open build/NativePlayDirect.app
```

1. 系统输出保持内置扬声器，调低音量。点菜单栏 AirPlay 图标，先用测试音开始播放。使用系统隔空播放面板时，只选远端音箱。面板里的本机会把主播放切回 Mac。本机同播由下方的「同时播放 Mac 内置扬声器」控制。
2. 勾选「同时播放 Mac 内置扬声器」。此选项独立保存，打开面板、切换音箱、停止播放或重启应用都会保留勾选。只有手动取消才关闭此选项。若 Mac 先响，增加 Mac 偏移，若 Mac 后响，减小偏移。输入毫秒数后点「应用」，可输入音箱名称并「保存预设」。从预设列表切换偏移，不会替你切换 AirPlay 目标。
3. 停止测试，打开目标应用开始播放。点「刷新」，选择音源会立即做两秒不静音的取音检测，首次需允许同播录制系统音频。主界面的「权限」只显示一盏灯。详情全绿时显示绿色，全红时显示红色，其余组合均为黄色。点击查看取音和辅助功能两项，也可重新检测。取音绿色表示已收到声音，黄色表示待确认，红色表示检测失败，白色表示测试音无需权限。开始播放时确认原生面板仍选中目标音箱。
4. 关闭面板可以继续播放。「停止播放」或退出可释放取音和本机输出。若原生面板选了本机或音箱掉线后声音回到本机，可能出现重音。请重新选择远端音箱或手动取消本机附加输出。

辅助功能仅供 MCP 自动读取和切换音箱。手选音箱时可以跳过，即使总灯为黄也可播放。点「权限 → 引导授权」查看当前应用路径，再点「打开辅助功能设置」。macOS 27.3 起可能显示 [System & App Protection Override](https://support.apple.com/en-us/149699)。请先核对应用和权限范围。

独立版使用内存中的 16 位立体声 PCM，不调用“音乐”、不启动 HTTP 服务、不安装驱动。苹果负责隔空播放传输，应用负责本机播放时序。原生面板负责列出接收器，实测未返回稳定的接收器 ID，预设需要手选。当前仅支持 44.1 或 48 kHz 的双声道内置输出。实机证据和其他边界见[独立版记录](docs/results/TASK-01-direct.md)。

## 运行“音乐”版

在装有 Xcode 16 或更高版本命令行工具的 macOS 15 及以上系统中执行

```bash
git clone https://github.com/othercat/native-airplay-bar.git
cd native-airplay-bar
bash build.sh --test
open build/NativePlayBar.app
```

日常可用 `bash build.sh --run` 重新编译并启动。默认只将临时签名的程序放在当前目录的 build 下。无需安装声卡驱动或管理员权限。

## 用系统“音乐”双播

1. 将系统输出保留在内置扬声器，先调低音量。点「读取扬声器」允许同播控制系统“音乐”。已授权且“音乐”正在运行时，打开面板会读取它的设备和勾选状态。
2. 在「播放端」勾选这台 Mac 和需要的音箱。列表支持滚动，列出“音乐”报告的所有支持音频的设备。面板可见时会定时刷新，保留待应用的选择。「重新读取」会丢弃本次未提交的改动。
3. 可先用每秒一次的测试音。点「交给音乐」时，同播会设置整组扬声器、核对选中状态，再打开本机流。这会替换“音乐”当前的播放内容。勾选成功后还需听音确认。
4. 停止测试，启动第三方播放器并播放，点「刷新」，选择音源再点「交给音乐」。浏览器取音包含该应用内所有发声的标签页。修改播放端后再次点击「交给音乐」应用更改。

不使用自动化时，可点「仅启动流」和「复制地址」，在“音乐”按 ⌘U 粘贴打开，并在“音乐”内选扬声器。等待连接时，选中应用的原声也会被静音。停止或退出同播可恢复直放。隐藏面板会继续播放。

两端同步不代表声音与视频画面同步。AAC 编码与播放器缓冲可能增加播放、暂停或切歌的整体等待时间。

## “音乐”版技术与分发

- Core Audio Process Tap 捕获单个应用的立体声，收集该 App 包内的音频辅助进程，排除同播自身和系统“音乐”。受保护内容可能无法取音。
- 以实际采集聚合设备的时钟为准，支持 44.1 和 48 kHz。系统编码器输出双声道 AAC-LC，目标 256 kbps。仅绑定本机回环随机端口和随机路径。停止即关闭。不要分享地址，播放器可能保留最近打开的地址。
- 通过系统“音乐”公开脚本字典及 Apple Events 读取和设置设备，用持久标识匹配。设备名不拼接到脚本中。无需辅助功能、模拟点击、外部脚本工具或安装虚拟声卡。不使用私有路由、手调延迟、麦克风校准或自研 AirPlay 协议。
- 构建开启 Hardened Runtime 并声明 [Apple Events 权限](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.automation.apple-events)。临时签名仅供本地开发，升级可能需重新授权。对外直接分发前还需 Developer ID 签名、[公证](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)及干净机器验收。未验证 App Sandbox 或 Mac App Store 分发。
- [独立输出组调查和本轮实测](docs/results/TASK-01-speakers.md)

## 测试

GitHub Actions 的验证和预览发布都只使用 macOS。音频队列和本机传输测试与应用构建在同一台 macOS runner 上运行。

`bash build.sh --test` 验证编译、签名、PCM 和系统 AAC 编码。执行 `build/NativePlayBar.app/Contents/MacOS/NativePlayBar --check-ui` 检查脚本编译与模拟设备勾选。用 Python 3、C 编译器和 FFmpeg 执行 `python3 Tests/check.py` 验证音频队列和本机传输。`xcrun swift Tests/inspect-routes.swift` 只读统计 Core Audio 输出与传输管理器。自动化检查不证明声学同步。

## 许可和来源

项目整体按 [GNU GPL 第 3 版](LICENSE) 发布（`GPL-3.0-only`）。第三方 MIT 文件保留原有许可及版权，详见 [NOTICE.md](NOTICE.md)。

个人签名的自用构建可使用[本机个人更新通道](docs/release.md#个人更新通道)。公开版仍从 GitHub Releases 获取更新。
