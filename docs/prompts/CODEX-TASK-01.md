# 本机 Codex 开工 · TASK-01

请在当前 Mac 上完成 [TASK-01](../tasks/TASK-01.md)。目标是用苹果原生的音频设备选择器，让这台 Mac 内置扬声器与同一网络上的 HomePod 同时播放网易云音乐，用户完全不用调延迟。

1. 阅读根目录 README、NOTICE 和 TASK-01。检查当前目录、远端、分支、工作区状态和现有测试结果。仓库为 `othercat/native-airplay-bar`，基线为 `origin/dev`。保留已有工作，首次从最新 dev 建立 `task/task-01-native-playback`，已有该任务分支时先检查并接续。
2. 用 `sw_vers`、`uname -m` 和 `xcrun swiftc --version` 核对环境。执行 `bash build.sh --test` 和 `build/NativePlayBar.app/Contents/MacOS/NativePlayBar --check-ui`，有 FFmpeg 和 Python 3 时也执行 `python3 Tests/check.py`。定位任何编译或运行错误并修复。检查签名和产物，打开 `build/NativePlayBar.app`。
3. 在设备可用时先验证系统“音乐”的双选基线，再试独立入口，必要时试“音乐”入口。使用本机原生面板核实两个勾选是否同时保留。使用测试音核对输出，再接网易云。只在需要系统授权或人耳确认时让用户参与，避免要求用户自己测延迟。不可将可见的设备列表、播放器进度、两个远程音箱或 CI 成功当作本机双播证据。
4. 若实机发现故障，优先把问题缩小到采集、流封装、播放器、路由或播放生命周期，添加复现检查后做最小修复并复测。不要使用私有 API、麦克风校准、固定补偿毫秒数或第二条本机直放。若系统无法实现双选，同步记录两种入口各自的实机结果。
5. 完成能做的测试后，在 `docs/results/TASK-01.md` 写明实测与未验证项。禁止把录音、真实地址、令牌、设备名或账号信息推到公开仓库。遵循 GPLv3 及第三方 MIT 许可。提交并推送任务分支，提供提交链接、可复现结果、仍需确认的事项。不要自动合并或发布二进制包。
