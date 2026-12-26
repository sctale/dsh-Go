# SPEC：朗读默认内置 Edge TTS（晓晓，免 Key）（2.4.5）

- 日期：2026-12-26
- 背景：用户反馈「朗读的声音能否帮我内置默认 edgetts」，并指定使用 Edge TTS 的 Xiaoxiao（晓晓）声音；此前默认是 DeepSeek，无账号/API Key 时需手动切到手机自带。
- 目标：内置 Microsoft Edge 在线朗读声音（`zh-CN-XiaoxiaoNeural`），免 Key、免登录；设为朗读默认声音，并同步用于伙伴小屋跟随与语音通话朗读；Edge 不可达时仍沿用现有手机系统 TTS 回退。

## 实现

- `app/lib/companion/edge_tts.dart`（新增，纯 Dart）：
  - 移植 edge-tts 的 DRM v2 `Sec-MS-GEC` token（Windows file time 5 分钟窗口 + CS64/SHA256 变体），已用 edge-tts 7.3.1 固定时间向量校验。
  - WebSocket 连接 `wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1`（TrustedClientToken + ConnectionId + Sec-MS-GEC + Sec-MS-GEC-Version=2-143.0.3650.75），发送 `Path:speech.config`（48kbps 24k mono MP3）与 SSML（voice `zh-CN-XiaoxiaoNeural`，XML 转义/不可见字符清理），解析二进制音频帧与 `Path:turn.end`，返回 MP3 字节；支持超时/停止取消；自定义 `User-Agent` 浏览器头（避免 Dart 默认 UA 被服务 403）。
- 声音来源 `CompanionVoiceSource` 新增 `edge`（排首位）：
  - `CompanionVoiceSettings.configured` 对 edge 恒 true；`fetchCompanionVoice` / `fetchEdgeCompanionVoice` 取 MP3；`CompanionSpeaker._download` 直接走 Edge WebSocket（带 stopped 取消），失败沿用手机 TTS 回退。
  - `CompanionVoicePage` 在非鸿蒙/非伙伴小屋专属页提供「Edge TTS（晓晓）」来源（鸿蒙无该播放器，不显示）；`speechVoiceLabel` 同步显示名称。
- 默认值与迁移（`speech_settings.dart`）：
  - 朗读默认 source 改为 `edge`（鸿蒙保持 DeepSeek 默认）；伙伴小屋默认仍跟随朗读。
  - 已有旧安装保存的 `system`（手机自带）声音一次性迁移到 `edge`（`speech_voice_edge_default_v1` 标记，之后用户手动选回手机自带不再迁移）；DeepSeek/OpenAI/预设/自定义保持不变。
- 文案（`companion_zh/en/es/ja/ko/ru.arb` 新增 `companionVoiceEdge` / `companionVoiceEdgeHint`）：Edge TTS（晓晓）/ 微软 Edge 在线语音 · 晓晓，免 Key，需联网；重新生成 l10n。
- 文档与版本：`docs/guide` 语音说明与 README 中英补充默认 Edge TTS；版本 2.4.5+1。
- 测试：
  - 新增 `test/companion/edge_tts_test.dart`：DRM v2 固定时间向量；本地 WebSocket 服务验证 config/SSML 发送、Xiaoxiao 声音、二进制音频帧与 turn.end 解析。
  - 新增 `test/speech/edge_voice_default_test.dart`：新安装默认 Edge、旧 system 一次性迁移、显式来源不被迁移、阅读声音行显示 Edge。
  - 更新 `test/companion/companion_voice_test.dart` 的 Android 来源顺序；`test/speech/voice_call_page_test.dart` 的既有通话用例固定使用 DeepSeek 假语音（避免测试触网）。

## 非目标

- 不提供 Edge TTS 多声音选择（按要求固定晓晓）；不修改腾讯/微软账号或官方 API 约定。
- 不改语音识别/通话识别链路；不改鸿蒙默认声音（鸿蒙仍用原 DeepSeek 流式语音/系统语音）。

## 验收

- [ ] `flutter analyze --no-pub` 无问题；Edge/声音/通话相关测试通过；真实网络 Edge 合成探测通过。
- [ ] 版本 2.4.5+1；arm64 release 构建校验；提交/推送/tag v2.4.5；GitHub Release 与工坊同步、线上验收；回填 SPEC/review。

## 验证记录

- `flutter analyze --no-pub`：No issues found（清理临时探针与多余导入后 22.5s）。
- 真实网络探测（Dart 直接调用 `edgeSynthesize('你好，这是语音朗读测试。')`）：成功返回 MP3 17,568 字节（本机 edge-tts 7.3.1 独立验证同源可用）。
- `test/companion/edge_tts_test.dart`：2 通过（DRM 向量匹配、本地协议帧解析）。
- `test/speech/edge_voice_default_test.dart`：4 通过（新装默认 Edge、旧 system 迁移一次、显式来源保留、设置行名称）。
- `test/companion/companion_voice_source_test.dart` / `companion_voice_test.dart`：全部通过（Android 来源列表已含 edge）；`test/speech` 其余测试中仅 `voice_call_page_test` 的既有 BackdropFilter 毛玻璃断言失败（2.4.0 默认关闭装饰效果后的旧断言，与本次无关）。

- arm64 release（`build-name 2.4.5`、`build-number 12262258`、`DSH_APP_VERSION=2.4.5+12262258`、`DSH_SELF_UPDATE=false`，Gradle 355.7s）：
  `D:\V-Coding\dsh-Go\dsh-go-v2.4.5-arm64.apk`（287,891,200 字节 = 274.6 MB，versionName 2.4.5，versionCode 12262258，
  SHA256 `aecfaf3d6b3a192f5c001d8f9d68f8ac1d8284eb25958ae3aedeb9a1f16ef9c4`）；`check_apk_jni.py` 通过、
  aapt2 `arm64-v8a`、apksigner v2 通过（Android Debug 证书 SHA-256 `99bf40…`，与 2.4.0–2.4.4 同证书，可直接覆盖升级）。
- 回归：`edge_tts_test`、`edge_voice_default_test`、`companion_voice_source_test`、`companion_voice_test`、`voice_settings_test`、`tavern_read_aloud_stop_test` 共 160 通过。

## 发布记录（2026-12-26）

- 代码提交 `a2934deff`（42 files），push `main`，tag `v2.4.5`。
- GitHub Release v2.4.5：`https://github.com/sctale/dsh-Go/releases/tag/v2.4.5`，资产 `dsh-go-v2.4.5-arm64.apk`
  （287,891,200 字节 = 274.6 MB，digest `sha256:aecfaf3d…16ef9c4`），`publishedAt 2026-12-26T15:06:58Z`。
- 工坊：`sctale-workshop/site-data.js` 的 `dsh-go` 条目升 2.4.5（SPEC `specs/2026-12-26-dsh-go-2.4.5.md`）；
  `sync-dist.sh` 重建 dist；`verify-site.mjs` 9 个作品 / dist / 直接下载 200、gh-proxy.com 9/9 可用、ghfast.top
  本机已知不可达保留节点；
  Qoder Sites actionId `f7e9f462-ee0e-4b4a-bb0a-d1e964b70c6a`（prepare pending → 同参重试 written → publish）
  → `published: true` / `readiness: publication_completed` / `operation.state: succeeded`。
- 线上验收：`/` 200；线上 `site-data.js` 的 `dsh-go` 已为 `2.4.5 / 2026-12-26 / 2026-12-26T15:06:58Z / 274.6 MB /
  .../download/v2.4.5/dsh-go-v2.4.5-arm64.apk / releases/tag/v2.4.5`，notes 为 2.4.5 内容；GitHub 直链 200（287,891,200 字节）。
