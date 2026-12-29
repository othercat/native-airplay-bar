# 发布独立版

GitHub Actions 对语义版本标签触发预览发布。版本字符串对应标签去掉 v，CFBundleVersion 为每次递增的正整数。使用 macOS 15 runner，构建 arm64 和 x86_64 通用程序。推送标签前先检查任务分支的 Verify 结果。仅发布独立版。不要将签名私钥、用户配置、预设、测试音频、局域网设备名或本地产物加入 Git。

- `scripts/sparkle.sh` 按 SHA-256 验证固定版本的官方框架。更新公钥已写入 Direct/Info.plist。专用签名私钥由本机钥匙串和仓库 Actions Secret `SPARKLE_PRIVATE_KEY` 保管，不能随重建重新生成。
- 发布时从前一份包含 appcast 的预览版取得 ZIP，用 Sparkle 生成完整包和差分。检查签名、包大小、版本、下载地址、补丁还原、代码签名和应用目录一致性。缺少上一版或差分验证失败时停止发布。首版 v0.2.0 例外。
- 预览版使用临时签名，宿主未启用 Hardened Runtime，保留框架供应商签名。分发版需单独配置 Developer ID 与公证，不要向 CI 上传个人 Apple 登录资料。Personal Team 只用于本机开发测试。
- 在「检查更新」中读取本仓库发布元数据，过滤草稿和无 appcast 的版本，取最新版本的固定资产地址。每个版本的 appcast 只包含该版本和从上一版生成的差分。首次安装或跨多版使用完整包。预览版不会定时自动安装。
- 发生故障时保留旧版 ZIP 和 SHA256SUMS，停止继续发版，优先发布具有更高构建号的修复包。已安装的用户可退出后从旧版 Release 恢复。

## 本地复现

```bash
export SPARKLE="$PWD/build/sparkle"
bash scripts/sparkle.sh "$SPARKLE"
ARCHS="arm64 x86_64" bash build-direct.sh --test
python3 Tests/mcp.py build/NativePlayDirect.app/Contents/MacOS/NativePlayDirect
```

在有授权的签名机器上可用 `bash scripts/package.sh 输出目录 上一版本.zip` 进行本地差分演练，输出目录应为空。构建或测试本身不需要私钥。
