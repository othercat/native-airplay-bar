# NativePlayBar

在 macOS 上把选定应用的声音交给单个苹果播放器。保留独立播放器和系统“音乐”两条可对照的路径。设备同步交给苹果，不使用私有路由接口、第二路本地直放、固定延迟或麦克风校准。

## 构建和验收

- 先读 README.md、NOTICE.md 和对应的 docs/tasks 工单。保留 GPLv3 和第三方 MIT 声明。
- macOS 15 以上使用 `bash build.sh --test`，再执行 `build/NativePlayBar.app/Contents/MacOS/NativePlayBar --check-ui`。有 FFmpeg 时用 Python 3 运行 `Tests/check.py`。
- 按工单检查原生面板、输入信号、客户端连接和实际听感，分别记录。公开记录中不包含设备名、账号、音频、浏览记录、临时地址或令牌。

## 项目操作授权

本仓库尚无已登记的长期授权。TASK-01 的单次范围和验证记录见 [实机报告](docs/results/TASK-01.md)，不延伸至其他工单。后续操作以当前用户请求和全局约定为准。
