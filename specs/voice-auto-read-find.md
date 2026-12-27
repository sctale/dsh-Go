# SPEC：朗读增强（自动朗读、Edge 声音与语速）与对话内查找（2.4.7）

- 日期：2026-12-27
- 背景：用户要求「根据我们的项目经验和使用习惯，改造 DSH Go，让软件功能更强大，但不要让软件变得卡顿」。本轮在保持默认精简、零常驻开销的前提下，强化每天最常用的朗读链路，并补齐长对话里定位消息的能力。
- 目标：
  1. **朗读增强**：设置 › 语音 › 朗读新增「自动朗读新回复」（默认关，仅对话页前台时每轮结束后朗读最后回复）；Edge TTS 从固定晓晓升级为 6 种中文声音（默认仍晓晓）+ 5 档语速（默认 1.0×），回复朗读 / 伙伴小屋跟随 / 语音通话统一生效，可在朗读的声音页直接切换与试听。
  2. **对话内查找**：`/` 指令新增 `/find [关键词]`，弹出查找面板，在当前对话已加载的提问与最终回答里按关键词查找（高亮片段），点结果跳到那条消息；不在后台建索引、不增加列表重建。

## 改动清单

- [x] Edge TTS：`edge_tts.dart` 新增 `edgeVoices`（6 个中文声音）与 `edgeRates`（-20/0/25/50/100），`edgeSynthesize` 支持 `ratePercent` 写入 SSML `rate`。
- [x] 声音设置：`CompanionVoiceSettings` 新增 `edgeVoice`（默认 `zh-CN-XiaoxiaoNeural`）与 `edgeRate`（默认 0），持久化与旧数据回退；`fetchEdgeCompanionVoice` 传入；`CompanionSpeaker.settings` 在音色/语速改变时停止当前朗读。
- [x] 声音页 UI：`CompanionVoicePage` 选中 Edge 时显示「声音」单选列表与「语速」分段；`speechVoiceLabel` 显示 `Edge TTS · 当前声音`；文案更新 6 语言。
- [x] 自动朗读：复用朗读设置中闲置的 `on`（`speech_voice_enabled`）作为「自动朗读新回复」开关（默认关）；`VoiceSettingsPage` 朗读区新增开关行；`ChatScreen` 监听当前会话 `running` true→false，在当前对话页前台且非通话时朗读最后一条完整助手回复（失败/停止/工具收尾/正在读同一条不重复触发），失败提示复用 `speechErrorText`。
- [x] 对话内查找：新增 `lib/state/session_find.dart`（纯函数：只收提问与每轮最终回答，支持多关键词、全角/大小写折叠、片段截取）与 `lib/ui/chat/session_find_sheet.dart`；`appSlashCommands` 增加 `find`（`_order` 排在 `model` 后）；`chat_screen._runSlash` 支持 `/find [关键词]`，点结果通过 `chatRevealProvider.reveal(messageId:, toTurn: true)` 定位。
- [x] 指南：`docs/guide/zh|en/01-chat.md` 更新朗读（默认 Edge 晓晓、自动朗读、声音与语速）与指令（`/find`）；版本行 2.4.7 并 `guide_sync.py` 同步。
- [x] 测试：Edge SSML（voice/rate）与设置默认/持久化；自动朗读（开关、running 下降沿、关闭不读、失败/后台不读）；查找纯函数与 `/find` UI/跳转；更新受影响的旧断言。
- [x] 版本 2.4.7+1、门禁、analyze、affected tests、arm64 release 构建校验、提交/推送/tag v2.4.7、GitHub Release 与工坊同步、线上验收、回填 SPEC/review。

## 非目标

- 不做锁屏/后台自动朗读，不做朗读句子级高亮（Edge 无字位同步）。
- 查找只覆盖当前已加载的消息里的提问与最终回答；不搜折叠的过程/工具输出，不建本地全文索引。
- 不改 DSH 引擎/协议、不改默认的精简与性能策略；不新增权限。

## 验收

- [x] `flutter analyze --no-pub` 无问题；受影响测试通过；门禁三件套通过。
- [x] 版本 2.4.7+1；arm64 release 构建校验（aapt2 / apksigner / JNI）；GitHub Release v2.4.7 与工坊线上验收。

## 验证记录

- 新增/相关测试：`test/companion/edge_tts_test.dart`、`test/speech/edge_voice_default_test.dart`、`test/companion/edge_voice_options_test.dart`、`test/speech/auto_read_test.dart`、`test/chat/session_find_test.dart`、`test/settings/voice_settings_test.dart`、`test/chat/slash_pick_intent_test.dart`、`test/chat/slash_hint_visibility_test.dart`、`test/chat/slash_palette_dismiss_test.dart`、`test/chat/turn_landing_test.dart` 共 67 通过；`usage_commands_test`、`companion_voice_source_test`、`auto_read_test`、`edge_voice_options_test` 复跑 27 通过。
- 本机已知/基线失败：`voice_call_page_test` 的 Android BackdropFilter 毛玻璃断言（2.4.0 默认关装饰效果后的旧断言）；`chat_features_test` / `chat_shell_test` 的 golden 像素差异（Windows 渲染与 Linux 基线不同，`slash palette` golden 因新增 `/find` 行需在 Linux CI 更新基线）；`companion_voice_test` 76 通过（无失败）。
- 门禁：`l10n_merge.py --check`（114 parts / 12006 keys）、`guide_sync.py --check`（40 files）、`check_docs_hygiene.py` 通过。
- `flutter analyze --no-pub`：No issues found（11.5s；移除 2 个测试未用导入后）。
- arm64 release（`build-name 2.4.7`、`build-number 12271656`、`DSH_APP_VERSION=2.4.7+12271656`、`DSH_SELF_UPDATE=false`，Gradle 580.2s）：
  `D:\V-Coding\dsh-Go\dsh-go-v2.4.7-arm64.apk`（287,909,656 字节 = 274.6 MB，versionName 2.4.7，versionCode 12271656，
  SHA256 `a6abc20d61b7ace40c3372abefe82aafba35dbf4a3ad0c64108c0100253f1eb7`）；`check_apk_jni.py` 通过、
  aapt2 `arm64-v8a`、apksigner v2 通过（Android Debug 证书 SHA-256 `99bf40…`，与 2.4.0–2.4.6 同证书，可直接覆盖升级）。

## 发布记录（2026-12-27）

- 代码提交 `58458991a`（69 files），push `main`，tag `v2.4.7`。
- GitHub Release v2.4.7：`https://github.com/sctale/dsh-Go/releases/tag/v2.4.7`，资产 `dsh-go-v2.4.7-arm64.apk`
  （287,909,656 字节 = 274.6 MB，digest `sha256:a6abc20d…253f1eb7`），`publishedAt 2026-12-27T09:08:55Z`。
- 工坊：`sctale-workshop/site-data.js` 的 `dsh-go` 条目升 2.4.7（SPEC `specs/2026-12-27-dsh-go-2.4.7.md`）；
  `sync-dist.sh` 重建 dist；`verify-site.mjs` 9 个作品 / dist / 直接下载 200、gh-proxy.com 9/9 可用、ghfast.top
  本机已知不可达保留节点；
  Qoder Sites actionId `672363f2-7558-4d2a-b11f-7ff8bf26f380`（prepare pending → 同参重试 written → publish）
  → `published: true` / `readiness: publication_completed` / `operation.state: succeeded`。
- 线上验收：`/` 200；线上 `site-data.js` 的 `dsh-go` 已为 `2.4.7 / 2026-12-27 / 2026-12-27T09:08:55Z / 274.6 MB /
  .../download/v2.4.7/dsh-go-v2.4.7-arm64.apk / releases/tag/v2.4.7`，notes 为 2.4.7 内容；GitHub 直链 200。
