# TASK-01 后续验证与独立输出组调查

在 `9ad2231` 后的本机修改中移除独立播放器。保留 [原始对照结果](TASK-01.md)。以下结论来自 2026-12-29 的本机检查与厂商资料，没有安装 SoundSource 或其他音频驱动。

## SoundSource 能确认的部分

1. [输出组手册](https://www.rogueamoeba.com/support/manuals/soundsource/?page=output-groups)说明，应用或系统可使用一个虚拟输出，组中可以同时包含内置、外接、蓝牙和 AirPlay 设备。该组在 SoundSource 运行时可用。
2. [厂商技术说明](https://www.rogueamoeba.com/support/knowledgebase/?showArticle=AirfoilMacNoDevice)明确指出，SoundSource 使用 macOS 内置的 AirPlay API。[AirPlay 产品说明](https://www.rogueamoeba.com/soundsource/airplay.php)也支持把开启了“隔空播放接收器”的其他 Mac 作为目标。
3. [发布记录](https://rogueamoeba.com/support/releasenotes/?product=SoundSource)提到混合输出的初始同步和多路 AirPlay 长时间漂移修复。厂商未在这些资料中披露具体调用、时间戳分配、缓冲或补偿算法。无法据此断言它调用控制中心界面、使用私有协议、为每台接收器创建独立 HAL 设备，或完全由 Apple 负责混合设备同步。

## 在本机能用的接口

- [Mac 控制中心](https://support.apple.com/zh-cn/105068)不能多选 AirPlay 扬声器。本机原 AVPlayer 选择器在 Mac 和 mini 间互斥，系统“音乐”可双选。三者行为分别核验。
- `xcrun swift Tests/inspect-routes.swift` 在系统默认输出为内置、系统“音乐”选中本机和 mini 时返回 5 个 HAL 输出，其中内置 1 个、AirPlay 0 个。公开的传输管理器列表和 AirPlay 端点数均为 0。此结果只代表该路由状态。[音频 MIDI 设置](https://support.apple.com/zh-cn/guide/audio-midi-setup/ams7c093f372/mac)需要可用的音频设备。此时未发现能直接加入多输出设备的 mini。
- [AVRoutePickerView](https://developer.apple.com/documentation/avkit/avroutepickerview)可让用户选媒体接收器。[AVRouting](https://developer.apple.com/documentation/avrouting)还支持添加自定义协议设备。[MusicKit 队列](https://developer.apple.com/documentation/musickit/musicplayer/queue/entry)使用可播放的音乐项目。未找到可将第三方实时 PCM 注入 MusicKit，并控制内置扬声器与 HomePod 同组的公开入口。

## 免用系统“音乐”的可行性

已有 SoundSource 的用户可先在输出组中勾选内置输出与目标音箱，再将网易云的输出直接指定为该组。其[快捷指令](https://www.rogueamoeba.com/support/manuals/soundsource/?page=shortcuts)提供 Get Device List、Create an Output Group、Set Output Group Devices 和 Set Source Device。可先记录原路由，创建临时组，验证网易云独占路由、双端实听、暂停及重连，最后恢复原选择。该方案依赖第三方产品，未在本机实测，也无法保证厂商内部不转码。

对于只安装同播的 Mac，后续应先验证在系统手动选中单一 AirPlay 输出时 HAL 是否出现可用端点，以及能否在恢复内置默认输出后继续使用该端点。随后才能评估公共 API 的组时钟与同步能力。尚无经过实测、同时满足独立运行和苹果负责同步的实现。未引入私有 API、自研传输协议、手动补偿、麦克风校准或第二路本机回放。

## 本轮整改与复测

- 新版面板按系统“音乐”的音频设备列表生成复选框，用持久标识匹配。实机显示 5 台。网易云交接时验证本机单选和本机加 mini 双选，原生面板与设备 selected 标志一致，双选时两个 active 标志为真。其他 3 台未被选中。设备查询和控制只使用 Apple Events。CUA 仅用于开发验收。
- 原采集 tap 报告 48 kHz，传入的帧率约 44,094 帧/秒，12.030 秒内仅产生标称 11.051 秒的音频。改用实际提供回调的聚合设备标称采样率。系统 AAC 转换器原先实际设置为 128 kbps，现显式设置为 256 kbps 恒定码率策略。
- 最终版本的本机流检查读到双声道 44.1 kHz，12.012 秒内产生 12.005 秒的音频，AAC 载荷约 256 kbps。该段处于等待音源状态，只验证传输时基。以 44.1 和 48 kHz 分别发送合成双声道测试信号，经项目编码器、回环 HTTP 和 FFmpeg 解码，输入输出均为 262,144 帧，左右声道分别为 997 和 1,501 Hz。未保存用户音频，未确认修复后原曲的主观听感。
- 补充试验使用静音 WAVE 数据。无范围支持的流只收到探测请求，提供长度和 HTTP Range 后“音乐”进入播放并保持双选。未做声音与持续播放验收，未加入产品。
- 编译、严格验签、界面和离线传输测试通过。16 台模拟设备覆盖滚动、重名、重排、离线、移除与空选。仅测试本机临时签名，未做跨机发行验收。
