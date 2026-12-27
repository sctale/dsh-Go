# SPEC：修复语音通话被自己的声音打断（2.4.8）

- 日期：2026-12-27
- 问题：用户反馈语音通话「有很大问题，经常被自己打断」。

## 根因

1. 2.4.5 把默认朗读声音改为 Edge TTS 后，通话回复走 `SpeakerOut`（`canDuck=false`）。`VoiceCallController._onAudio` 收到原生 `SpeechStart(over: true)` 时，只要输出 `canDuck=false` 就立即 `_cutIn()`：停止朗读并中断本轮生成。
2. Edge TTS、手机自带 TTS 及外部服务通过 `ClipPlayer` / `TextToSpeech` 以 `USAGE_MEDIA` 播放（媒体通道），而通话采集是 `VOICE_COMMUNICATION` + 平台 `AcousticEchoCanceler`；系统 AEC 的参考通常是通话通信音频，媒体声音不被参考，外放时被麦克风拾取达到 `SpeechGate` 门限 → 触发 `SpeechStart(over: true)` → 立即自打断。同时媒体通道也不跟随通话的听筒/免提/耳机路由。
3. 实时字幕识别（`live()`）在 `_over` 状态把 ≥4 字的语音当成插话，同样可能把自己朗读的内容当成用户在说话。
4. 影响：DeepSeek 流式声音（PCM、可 duck）原本先降音量、按识别词判断；默认切 Edge 后该路径退化成「一有声响就切」，表现为经常被自己打断。

## 改动

- [x] Dart 打断判定（`lib/speech/call/turn_words.dart`、`voice_call.dart`）：
  - 新增 `looksLikeEcho(said, spoken)`：忽略标点/空白/大小写后比较 2-gram，≥60% 落在正在朗读的回复文本里即视为回声（短词与无关语音不算）。
  - `SpeechStart(over: true)`：`canDuck=false` 的声音不再立即 `_cutIn()`、也不启动按时间硬切；仅标记 `_over=true`，等实时识别/整句识别确认是用户说话（非回声）后才切。`canDuck=true`（DeepSeek 流）保持原 duck + `confirmAfter` 行为。
  - `SpeechOutStarted` 在 `_over && canDuck` 时才 duck；不可 duck 的替换语音不再立即掐断。
  - `_recognize`：`_over` 期间识别文本是回声 → `_carryOn()`（继续读，不发消息、不 interrupt）。
  - `live()`：`_over` 期间 live 文本是回声 → 忽略；否则原有规则（≥4 字且非附和词 → `_cutIn`）。
- [x] 原生通话音频路径（Kotlin）：
  - 新增 `speech/CallAudio.kt`（进程内 `active` 状态）；`SpeechPlugin.startCall` 成功后置 true、`endCall` 置 false。
  - `ClipPlayer.play(file, attributes)` 支持指定音频属性（通话中跳过额外的媒体焦点请求，依赖通话焦点）；`CompanionVoicePlugin` 的 `play` 在 `CallAudio.active` 时使用 `USAGE_VOICE_COMMUNICATION` + `CONTENT_TYPE_SPEECH`，否则维持 `USAGE_MEDIA`。
  - `CompanionVoicePlugin.speak` 每次按当前是否通话设置 `TextToSpeech.setAudioAttributes`（通话中用通信语音属性）；通话中不单独请求媒体焦点。
  - 效果：Edge TTS/手机 TTS 等声音进入通信音频路径，系统 AEC 可以把它当参考信号，同时跟随通话的听筒/免提/耳机路由。
- [x] 指南：`docs/guide/zh|en/01-chat.md`（及 `10-settings.md` 如有必要）说明不可降音量的声音（Edge 等）会先确认不是回声再打断；版本 2.4.8。
- [x] 测试：`turn_words` 新增 `looksLikeEcho` 用例；`voice_call_test` 更新「不可 duck 的替换语音」用例并新增：Edge 类不可 duck 声音遇回声不打断、识别回声继续读、识别真人语音才打断、live 回声被忽略、可 duck 行为不变。
- [x] 版本 2.4.8+1、门禁、analyze、受影响测试、arm64 release 构建校验、提交/推送/tag v2.4.8、GitHub Release 与工坊同步、线上验收、回填 SPEC/review。

## 非目标

- 不改通话识别方式、不更改默认声音（仍 Edge TTS 晓晓）；不涉及 Skydive/手机操控。
- 不改 `SpeechGate` 的能量阈值（先修音频路径与判定逻辑，避免误伤真人打断灵敏度）。

## 验收

- [x] `flutter analyze --no-pub` 无问题；`turn_words_test`、`voice_call_test` 等通过；门禁通过。
- [x] 版本 2.4.8+1；arm64 release 构建与校验；GitHub Release v2.4.8 与工坊线上验收。

## 验证记录

- `flutter analyze --no-pub` → No issues found（236.9s）。
- 测试：`test/speech/` 全目录 123 通过、1 项已知旧失败（`voice_call_page_test` 的 Android BackdropFilter 毛玻璃断言，2.4.0 默认关装饰效果后的旧断言，与本轮无关）；`turn_words_test.dart` 新增 `looksLikeEcho` 用例（中英文回声/短词/无关语音）；`voice_call_test.dart` 新增并调整：不可降音量声音的回声不打断、识别真人语音才接管、停词只停播不发、live 回声忽略/真人 live 接管、替换语音等待真词；`speech_out_test.dart`、`auto_read_test.dart` 通过；`turn_words_test.dart` + `voice_call_test.dart` + `speech_out_test.dart` + `auto_read_test.dart` 61 通过。
- 门禁：`l10n_merge.py --check`（114 parts / 12006 keys）、`guide_sync.py --check`（40 files）、`check_docs_hygiene.py` 通过。
- arm64 release（`build-name 2.4.8`、`build-number 12271828`、`DSH_APP_VERSION=2.4.8+12271828`、`DSH_SELF_UPDATE=false`，Gradle 500.1s，Kotlin 原生改动编译通过）：
  `D:\V-Coding\dsh-Go\dsh-go-v2.4.8-arm64.apk`（287,912,512 字节 = 274.6 MB，versionName 2.4.8，versionCode 12271828，
  SHA256 `93c5daab30b800ca7fd578cd10ac6947ea6c467592badee7f0bffe1e9c2512b1`）；`check_apk_jni.py` 通过、
  aapt2 `arm64-v8a`、apksigner v2 通过（Android Debug 证书 SHA-256 `99bf40…`，与 2.4.0–2.4.7 同证书，可直接覆盖升级）。
- 未验证：真实声学回声消除/通话音频路由效果无法在模拟器验证，需在真机（S25）上实测确认。

## 发布记录（2026-12-27）

- 代码提交 `caa743786`（19 files），push `main`，tag `v2.4.8`。
- GitHub Release v2.4.8：`https://github.com/sctale/dsh-Go/releases/tag/v2.4.8`，资产 `dsh-go-v2.4.8-arm64.apk`
  （287,912,512 字节 = 274.6 MB，digest `sha256:93c5daab…1e9c2512b1`），`publishedAt 2026-12-27T10:39:51Z`。
- 工坊：`sctale-workshop/site-data.js` 的 `dsh-go` 条目升 2.4.8（SPEC `specs/2026-12-27-dsh-go-2.4.8.md`）；
  `sync-dist.sh` 重建 dist；`verify-site.mjs` 9 个作品 / dist / 直接下载 200、gh-proxy.com 9/9 可用、ghfast.top
  本机已知不可达保留节点；
  Qoder Sites actionId `eab4467f-0fb7-4165-a1ee-724667976382`（prepare pending → 同参重试 written → publish）
  → `published: true` / `readiness: publication_completed` / `operation.state: succeeded`。
- 线上验收：`/` 200；线上 `site-data.js` 的 `dsh-go` 已为 `2.4.8 / 2026-12-27 / 2026-12-27T10:39:51Z / 274.6 MB /
  .../download/v2.4.8/dsh-go-v2.4.8-arm64.apk / releases/tag/v2.4.8`，notes 为 2.4.8 内容；GitHub 直链 200。
