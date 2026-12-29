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

## 本机 Personal Team 开发版

本机开发版沿用同一 Personal Team 的 Apple Development 身份和同一 bundle ID。首次从临时签名切换过来，可能需要用户重新确认系统音频和辅助功能授权。不要把个人证书、私钥、钥匙串或团队标识写入仓库及 Actions。仅带个人通道标记的构建会使用本机发布源。手动覆盖为公开预览版会更换签名身份。

本机使用已验证的 Sparkle 目录和明确指定的个人开发签名身份运行以下命令。只在本机设置环境变量，勿启用命令跟踪。不要凭名称自动选择团队。签名身份缺失时停止构建，避免回退到临时签名。

```bash
set -euo pipefail
: "${SPARKLE:?需指定已验证的 Sparkle 目录}"
: "${CODESIGN_IDENTITY:?需指定个人 Apple Development 身份}"
[[ "$CODESIGN_IDENTITY" != "-" ]]
export SPARKLE CODESIGN_IDENTITY
bash build-direct.sh --test
old="$HOME/Applications/NativePlayDirect.app"
new="$PWD/build/NativePlayDirect.app"
requirement() { codesign -d -r- "$1" 2>&1 | sed -n 's/^.*designated => //p'; }
old_req="$(requirement "$old")"
new_req="$(requirement "$new")"
[[ -n "$old_req" && -n "$new_req" ]]
codesign --verify --deep --strict "$new"
codesign --verify --strict -R="$old_req" "$new"
codesign --verify --strict -R="$new_req" "$old"
```

上述双向验证用于已有个人签名版本的后续升级。若任一检查失败，保留当前安装并核对身份。通过后再按当次部署授权替换应用，检查取音、辅助功能和本机 MCP。开发签名不作为其他 Mac 的公开分发方案。

### 个人更新通道

已经接入个人通道的 Mac 可在原工作区发布下一版。先递增 Direct/Info.plist 中两个版本号，审核改动并推送到 task/task-01-native-playback 分支。随后在签名 Mac 的干净检出中运行一次以下命令，使用已登录的 GitHub CLI、本机钥匙串、Xcode 和受管 Python。

```bash
bash scripts/personal-release.sh
```

脚本等待当前提交的 Verify 成功，核对工作流、分支、提交、构建产物及 SHA-256。Actions 只暂存三天通用可执行文件。MBP14 用本机已安装的 Apple Development 身份重新签名，验证新旧身份相互兼容，再以上次安装的真实应用为差分基线。本机 Sparkle 账户名使用 bundle ID 加 `.personal`，和公开版隔离。签名脚本只读现有密钥，缺少密钥会停止。个人通道不上传签名应用，不创建公开标签或 Release。公开版仍由原有 v 开头的版本标签触发。

签名清单、完整包和增量包存放于 `~/Workspace/ProcessingRoot/native-airplay-bar/PersonalUpdates/<构建号>/`。保留当前发布目录及 latest 文件。只有在差分还原、代码签名、文件比较和 Sparkle 选中增量包的检查都通过后，脚本才切换 latest。发布不会自动安装。首次切换需预先安装同一开发身份签署的个人通道过渡构建，原公开客户端无法直接发现个人通道。

个人版点「检查更新」时应用临时监听 IPv4 回环随机端口，用随机路径提供当前版本的清单和安装包。Sparkle 验证清单签名、bundle ID 与更新包签名。更新检查结束即关闭入口。未发布或校验失败时不会转到 GitHub 下载公开版。升级后悬停在「检查更新」上可查看该版本上次下载的包类型与字节数。核实最终安装还需检查版本号及签名。
