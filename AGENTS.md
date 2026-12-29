# NativePlayBar

“音乐”版使用系统“音乐”公开脚本接口，设备同步交给苹果。TASK-01 后续独立实验单独构建，用户允许本机第二路播放和按设备设置偏移。两版均不使用私有路由接口、自研 AirPlay 协议或麦克风校准。

## 构建和验收

- 先读 README.md、NOTICE.md 和对应的 docs/tasks 工单。保留 GPLv3 和第三方 MIT 声明。
- macOS 15 以上使用 `bash build.sh --test`，再执行 `build/NativePlayBar.app/Contents/MacOS/NativePlayBar --check-ui`。有 FFmpeg 时用 Python 3 运行 `Tests/check.py`。
- 独立版使用 `bash build-direct.sh --test`。已有独立版运行时用 `--check-only` 在暂存目录验证，保留运行中的应用。独立版记录见 [TASK-01 后续实验](docs/results/TASK-01-direct.md)。
- 按工单检查原生面板、输入信号、客户端连接和实际听感，分别记录。公开记录中不包含设备名、账号、音频、浏览记录、临时地址或令牌。

## 项目操作授权

本仓库尚无已登记的长期授权。TASK-01 的单次范围和验证记录见 [实机报告](docs/results/TASK-01.md)，不延伸至其他工单。后续操作以当前用户请求和全局约定为准。
