# 同播 · NativePlayBar

macOS 菜单栏实验。只接收选定 Mac 应用的声音，把一条音频流交给苹果播放器。目标是让这台 Mac 的内置扬声器和同一网络上的 HomePod 同时播放网易云音乐，由苹果管理设备同步，全程无需手动调整延迟或用麦克风校准。

**当前为技术验证版。** 请先确认原生面板能同时勾选“这台 Mac”和 HomePod，并实际听到两端同步出声。能同时选择多台远程音箱，仍然需要单独验证本机是否能加入。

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

## 三步验证

1. 将 Mac 系统输出保持在内置扬声器，先调低音量。以测试音启动「独立播放器」，点面板内苹果原生隔空播放按钮。观察能否同时勾选这台 Mac 和 HomePod。测试音每秒一次，无需麦克风或应用录音授权。
2. 若只能单选，停止后改选「“音乐” App」。点开始，选择「交给音乐」，再用“音乐”App 内的隔空播放按钮多选。首次交接可能请求自动化权限，并替换“音乐”中当前播放的内容。也可直接点「复制地址」并在“音乐”中按 ⌘U 打开流，地址只在本次会话中有效。这个实验入口会重新编码 AAC，可能增加切歌等待时间。
3. 确认其中一个入口能双播后，停止测试，打开网易云音乐并播放，点刷新，选择网易云音乐作为音源，沿用成功的入口。选定应用的原始输出在取音期间会被静音，停止或退出后恢复。用“音乐”时每次开始要打开新地址。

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
