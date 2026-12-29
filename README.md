# 同播 · NativePlayBar

macOS 菜单栏实验。只接收选定 Mac 应用的声音，把一条音频流交给苹果播放器。目标是让这台 Mac 的内置扬声器和同一网络上的 HomePod 同时播放网易云音乐，由苹果管理设备同步，全程无需手动调整延迟或用麦克风校准。

**当前为技术验证版。** [TASK-01 实机记录](docs/results/TASK-01.md) 中，一台 MacBook Pro 和一台 HomePod mini 通过系统“音乐”App 实现了双播。独立播放器在该环境中只能二选一。其他设备和系统版本请先用测试音确认。

[实机验收步骤](docs/tasks/TASK-01.md) · [Codex 开工说明](docs/prompts/CODEX-TASK-01.md) · [自动化测试](https://github.com/othercat/native-airplay-bar/actions/workflows/verify.yml)

## 运行

在装有 Xcode 16 或更高版本命令行工具的 macOS 15 及以上系统中执行

```bash
git clone https://github.com/othercat/native-airplay-bar.git
cd native-airplay-bar
bash build.sh --test
open build/NativePlayBar.app
```

日常可用 `bash build.sh --run` 重新编译并启动。默认只将临时签名的程序放在当前目录的 build 下。无需安装声卡驱动或管理员权限。

## 用系统“音乐”双播

1. 系统输出保持在内置扬声器，调低音量。在同播中保留默认的「“音乐” App」，以每秒一次的测试音点「交给音乐」。这会替换“音乐”正在播放的内容，首次使用可能请求自动化权限。
2. 点**系统“音乐”窗口内**的隔空播放按钮，同时勾选本机和 HomePod。重新打开面板检查勾选，并听两端是否同拍。测试音无需应用录音授权。
3. 停止测试，让网易云音乐开始播放。在同播中点「刷新」，选择网易云音乐，再点「交给音乐」。每次开始都会生成新地址。浏览器取音包含该应用内所有发声的标签页。

不使用自动化时，可点「仅启动流」和「复制地址」，在“音乐”按 ⌘U 粘贴打开。等待连接期间，选中应用的原声也会被静音。要恢复直放，请在同播中按「停止播放」或退出同播。隐藏面板会继续播放，点菜单栏图标或重新打开 App 可找回面板。

两端同步不代表声音与视频画面同步。AAC 编码与播放器缓冲可能增加播放、暂停或切歌的整体等待时间。

## 验证独立播放器

停止当前会话，选择「独立播放器」，点「开始播放」和面板内的隔空播放按钮。如果勾选第二端时第一端被取消，请停止并切回「“音乐” App」。不需要设置延迟。

请按需允许系统音频录制和本地网络访问。自动化权限只用于可选的「交给音乐」。请先停止同播再退出源应用。若听到回声或单端静音，记录现象，不需要调延迟。

## 设计约束

- 单个应用的 Core Audio Process Tap 捕获立体声，收集该 App 包内的音频辅助进程，排除同播自身和系统“音乐”。
- 独立模式通过内存中的 WAVE 流供给 AVPlayer，AVRoutePickerView 绑定这个播放器。采用公开 API。原生选择器显示哪些选项取决于 macOS 与当前播放路径。
- “音乐”模式将同一输入通过 AAC-LC 临时流供给系统“音乐”App。只绑定 127.0.0.1 的随机端口，使用随机路径。停止即关闭。不要分享地址。播放器可能保留最近打开的地址。
- 不做第二路本地直放，不使用麦克风、手调延迟、私有路由 API、第三方 AirPlay 协议栈或虚拟声卡驱动。隐私授权由系统控制。受保护内容可能无法取音。
- 菜单栏隐藏面板后继续播放。独立模式内存占用有上限，48 kHz 下单次虚拟 WAVE 时间线约 104 分钟。进程重启、输出设备变化或到达时间线上限后请停止并重新开始。

## 测试

`bash build.sh --test` 验证 macOS 编译、签名、内存 WAVE 流经 AVFoundation 读回的 PCM 与系统 AAC 编码。执行 `build/NativePlayBar.app/Contents/MacOS/NativePlayBar --check-ui` 检查两个面板状态和原生控件的播放器绑定。额外的 `python3 Tests/check.py` 需要 Python 3、C 编译器和 FFmpeg，验证音频队列及本机传输。自动化测试不连接 HomePod，不能证明设备同步。

## 许可和来源

项目整体按 [GNU GPL 第 3 版](LICENSE) 发布（`GPL-3.0-only`）。第三方 MIT 文件保留原有许可及版权，详见 [NOTICE.md](NOTICE.md)。
