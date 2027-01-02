<p align="center">
  <a href="README.md">English</a> · <b>简体中文</b>
</p>

# DSH Go（sctale 社区分支）

基于 [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) **v2.3.3**（`da15c4d81`）源码的社区分支，并选择性移植上游 **v2.4.0** 的 `8d197d8a9`（移动端本机引擎重启修复），发布 **Android arm64** 版本。Flutter 界面 + 内置补丁版 DeepSeek Harness 运行时（PRoot Ubuntu，runtime `0.3.0-rc.2`）。

本分支面向日常使用和三星 Galaxy S25（One UI 9）做了针对性调整。代码以 AGPL-3.0 发布；DSH Go 名称、标识与吉祥物等品牌素材归原作者所有，不在 AGPL 授权范围内，见 [ASSETS.md](ASSETS.md)。

## 下载

- **GitHub Releases：** [sctale/dsh-Go releases](https://github.com/sctale/dsh-Go/releases/latest) — APK 文件名 `dsh-go-v<版本>-arm64.apk`。
- **SCTale 工坊：** [https://pocket-workshop-oepevwxacy6.qoder.zone](https://pocket-workshop-oepevwxacy6.qoder.zone)（GitHub 慢时可走工坊，含备用镜像）。
- **仅 Android 8+ / arm64-v8a。** APK 使用本机 Android Debug 证书签名（2.4.0 起同证书，可直接互相覆盖升级）。如果手机上装过官方 DSH Go（签名不同），需先卸载再安装；卸载会清空对话、本机环境和设置。

## 本分支的改动

- **只保留内置 DSH 引擎：** 隐藏并禁用了外部 Agent 后端（Claude Code、Codex、Pi 等），移除了应用内自更新与论坛/社区入口；新版本通过发布页手动下载。
- **界面更干净：** 去掉启动画面、点 Star 提示、鲸屿卡片和花哨动效；首次启动的**精简模式**可收起伙伴小屋、酒馆与桌宠（数据保留，随时可再打开）。
- **语音：** 朗读默认使用内置 Edge TTS（晓晓），可选六种中文声音和五档语速；新增**自动朗读新回复**开关；`/find` 对话内查找；语音通话修复回声与自打断，并在通话中把声音切到通话音频通道；语音输入对齐 Qoder——常驻麦克风、实时上屏、**语音识别润色**与**常用词**；内嵌 **TinyASR**（Apache-2.0）并随包附带中文模型，可不依赖引擎或系统识别离线输入（自动模式在没有 DeepSeek 云端账号/API Key 时优先使用，也可在语音设置中直接选 **TinyASR**）。
- **三星 / One UI 9：** 自动刷新率在 App 前台保持最高模式，避免停下/再滚动时切档卡顿（代价是更耗电；省电可在 设置 › 性能 › 刷新率 选**系统**）。
- **手机操控：** 应用名单支持按应用名称和包名搜索添加。
- **分支默认值内置：** 本分支默认 `DSH_FORK=true`、关闭应用内更新、只保留内置 DSH 引擎；需要上游行为时显式传 `--dart-define=DSH_FORK=false`。

每个页面和设置项的说明见[使用指南](docs/guide/README.md)，代码结构见 [docs/architecture.md](docs/architecture.md)。

## 仍会连接上游服务的功能

本分支已去掉论坛/社区和应用内更新请求，但以下可选功能仍会访问原作者的公共服务：

- **插件市场与下载统计**使用 `go.chimneys.ai` / `dl.chimneys.ai`（市场索引与统计）。
- **托管分享链接**（分享配置）会把加密后的内容上传到 `go.chimneys.ai`，解密密钥只留在链接片段里；导出为文件或二维码在本地完成，不上传。
- **伙伴门廊邀请码**使用 `go.chimneys.ai/f`。
- **插件详情链接**指向 `go.chimneys.ai/p/<名称>`。

如果不安装插件、不用托管分享或门廊邀请，App 只会连接你配置的模型/API 与引擎主机。匿名统计默认关闭。

## 权限说明

Manifest 与上游共享，下面这些权限只在对应功能启用时才会用到：

- 麦克风：语音输入、语音通话与实时字幕。相机：扫码配对/扫描。通知：任务完成与实时活动。
- 存储 / 所有文件访问：可选的**访问手机文件**模式，把手机存储挂载到本机引擎的 `/sdcard`。
- 位置、日历、闹钟：可选的手机操控动作与后台保护。无障碍 / Shizuku / ADB：可选的手机操控。在其他应用上层显示：悬浮宠物。忽略电池优化：保持本机引擎后台运行。
- `WRITE_SECURE_SETTINGS` 通过可选的特权通道使用；`REQUEST_INSTALL_PACKAGES` 仅因与上游共享 Manifest 而保留，本分支构建已关闭应用内更新。

## 从源码构建

前置：Flutter 3.47.7、Android SDK/NDK，以及全新克隆后需要的运行时产物 `runtime/out/arm64-v8a`（不入库，约 193 MB）。先构建或恢复它：

```bash
git clone https://github.com/sctale/dsh-Go.git && cd dsh-Go
bash tooling/setup-toolchain.sh && source tooling/env.sh
bash runtime/build-runtime.sh arm64-v8a          # 需要 Linux x86_64 + 网络
python -I tooling/check_runtime_bundle.py arm64  # 按 manifest 校验 runtime/out
bash tooling/check-fork.sh                      # 本分支本地门禁（analyze、测试、生成器检查）
bash tooling/build-apk.sh -f arm64              # 默认已带 DSH_FORK=true + DSH_SELF_UPDATE=false
```

本分支发布用的实际命令为 `flutter build apk --release --flavor arm64 --target-platform android-arm64 --build-name <版本> --build-number <N> --dart-define=DSH_APP_VERSION=<版本>+<N> --dart-define=DSH_FORK=true --dart-define=DSH_SELF_UPDATE=false --no-pub`。请备份 `runtime/out` 及其 manifest；重建需要 Linux 环境。

## 仓库结构

- `app/` — Flutter 界面、Dart 客户端胶水、Android/iOS/鸿蒙原生外壳。
- `packages/` — `dsh_client`、`dsh_remote`、`dsh_tavern` 与 vendored `dartssh2`。
- `runtime/` — PRoot/Node 运行时、桥、补丁及构建产物 `runtime/out`（已忽略）。
- `tooling/` — 构建、校验和发布脚本。
- `docs/` — [使用指南](docs/guide/README.md)、[架构](docs/architecture.md)、设计文档。

## 问题反馈与上游

- 本分支问题反馈：[sctale/dsh-Go issues](https://github.com/sctale/dsh-Go/issues)；不接受外部 PR。
- 上游项目：[ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go)（基线 v2.3.3；上游 v2.4.0 已评估，仅移植 `8d197d8a9`）；上游重要更新逐次评估、只摘取需要的修复，见 [AGENTS.md](AGENTS.md)。

## 许可与致谢

- 代码：[AGPL-3.0](LICENSE)，`sdk/` 与 `examples/` 为 MIT；第三方声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
- 品牌与素材：DSH Go 名称、标识、吉祥物和内置伙伴素材按 [ASSETS.md](ASSETS.md) 处理。
- 致谢：[DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)、[ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go)、[ccch1mneyyy/dsh-TUI](https://github.com/ccch1mneyyy/dsh-TUI)、[ds-harness-remote](https://github.com/liguobao/ds-harness-remote)。
