# SPEC：语音输入对齐 Qoder（常驻麦克风 · 实时上屏 · 识别润色 · 常用词）（2.4.9）

- 日期：2026-12-27
- 背景：用户要求「语音输入功能模仿 QODER 的修改一下，QODER 的很完美」。Qoder 语音输入的要点：输入框麦克风随时可点、边说边实时上屏、转写后「语音识别润色」去掉口语停顿/重复并补标点、支持「常用词」纠正专有名词，检查后发送。
- 现状：DSH Go 已有长按/点按语音输入、流式识别模型（下载后实时上屏）、系统识别 partial、取消/音量条；但空稿时发送键才变成麦克风（有草稿只能长按发送键选「接着说」），转写结果不做任何润色，也没有常用词。

## 改动清单

- [x] 输入框麦克风常驻：空稿时发送键仍是麦克风（不变）；有草稿或 AI 正在回答（空稿显示停止键）时，右侧发送/停止键左边多一个麦克风键。点击在光标处插入（沿用现有 `VoiceInputController` 的锚点逻辑），长按按住说话；不抢占长按文字选字。
- [x] 语音识别润色（`lib/voice/speech_polish.dart`）：
  - 活动开关「语音识别润色」默认开启，可在 设置 › 语音 关闭；
  - 基础整理 `tidySpeech`：去独立口头禅/填充音（嗯/呃/额/唔/啊等，句首或标点间、不破坏“额头”等词）、句首犹豫短语（那个，/就是说，/然后呢，等）、重复短句（“我想问一下，我想问一下”）、多余空格/重复标点，并按常用词规范英文大小写与写法；
  - 模型润色：`SpeechRefiner` 通过当前模型渠道做一次短请求（DeepSeek 官方 API Key，或本机自定义 OpenAI 兼容渠道且密钥在本机保险库）；提示词要求只去口语、重复、口误并修饰标点/大小写、保留原意与中英混说、不改写不回答、常用词按表纠正；返回后清理围栏/包裹引号并限长，失败/超时/无可用渠道时保留基础整理；不向不可信地址发送密钥（官方只用 `api.deepseek.com`，自定义只用其配置的 Base URL）。
  - 控制器接入：转写完成后先做基础整理再上屏，随后异步请求模型润色；仅当该段文字未被编辑、未开始新一轮听写/取消时，用润色结果原位替换并保持光标；用户一旦编辑或发送则不覆盖。
- [x] 设置 › 语音：在识别方式后新增「语音输入润色」区：
  - `SettingsSwitchTile`（`voice-polish-switch`）：语音识别润色；
  - `SettingsTile`（`voice-hotwords`）：常用词，显示项数/未设置，点击打开文本编辑弹层（`showTextSheet`，每行或逗号分隔，保存到本地偏好）；footer 说明润色会把转写文本发给当前模型一次、不可用时仅基础整理、关闭后不发送。
- [x] 文案与说明：6 语言新增语音润色/常用词文案；更新流式识别模型文案（同时用于语音输入实时上屏）与指南（`01-chat.md`、`10-settings.md` 中英）。
- [x] 测试：`speech_polish` 纯函数（tidy、hotwords、提示词、HTTP 请求与响应解析/失败/限长）；`voice_input_settings` 持久化；`composer_voice_test` 更新（有草稿麦克风常驻、运行中麦克风+停止键）与润色原位替换/编辑不覆盖测试；设置页控件测试；受影响旧测试。
- [x] 版本 2.4.9+1、门禁、analyze、受影响测试、arm64 release 构建校验、提交/推送/tag v2.4.9、GitHub Release 与工坊同步、线上验收、回填 SPEC/review。

## 非目标

- 不改语音识别方式的优先级（仍按 自动/DeepSeek/系统/语音模型/云端），不自动下载 189 MB 流式模型，不加声纹识别/声卡选择/DJI Mic（桌面外设场景）。
- 不把音频发给润色模型，只发转写文本；不改语音通话链路。

## 验收

- [x] `flutter analyze --no-pub` 无问题；相关测试通过；门禁通过。
- [x] 版本 2.4.9+1；arm64 release 构建与校验；GitHub Release v2.4.9 与工坊线上验收。

## 验证记录

- `flutter analyze --no-pub` → No issues found（298.2s）。
- 测试：`speech_polish_test.dart`（基础整理/常用词/提示词与请求解析/失败回退）、`voice_input_settings_test.dart`（默认开启/持久化/常用词解析）、`composer_voice_test.dart`（常驻麦克风、运行中麦克风+停止键、润色原位替换、编辑不覆盖、关闭不润色）、`composer_geometry_test.dart`、`composer_rebuild_test.dart`、`voice_fallback_test.dart`、`voice_continuation_test.dart`、`voice_settings_test.dart`（含新开关与常用词弹窗）共 118 通过；仅 `composer_voice_test.dart` 的 2 项 golden 像素差异（本机 Windows 渲染与 Linux 基线不同，idle golden 在改动前即差异，需 Linux CI 更新基线）。
- 门禁：`l10n_merge.py --check`（114 parts / 12014 keys）、`guide_sync.py --check`（40 files）、`check_docs_hygiene.py` 通过。
- arm64 release（`build-name 2.4.9`、`build-number 12271918`、`DSH_APP_VERSION=2.4.9+12271918`、`DSH_SELF_UPDATE=false`，Gradle 372.0s）：
  `D:\V-Coding\dsh-Go\dsh-go-v2.4.9-arm64.apk`（287,920,496 字节 = 274.6 MB，versionName 2.4.9，versionCode 12271918，
  SHA256 `b61ca984cd0a6211b21422927d0b28855bb9ad115c7acf8e35c0a92e9ac61e13`）；`check_apk_jni.py` 通过、
  aapt2 `arm64-v8a`、apksigner v2 通过（Android Debug 证书 SHA-256 `99bf40…`，与 2.4.0–2.4.8 同证书，可直接覆盖升级）。

## 发布记录（2026-12-27）

- 代码提交 `14e10847f`（51 files），push `main`，tag `v2.4.9`。
- GitHub Release v2.4.9：`https://github.com/sctale/dsh-Go/releases/tag/v2.4.9`，资产 `dsh-go-v2.4.9-arm64.apk`
  （287,920,496 字节 = 274.6 MB，digest `sha256:b61ca984…ac61e13`），`publishedAt 2026-12-27T11:26:47Z`。
- 工坊：`sctale-workshop/site-data.js` 的 `dsh-go` 条目升 2.4.9（SPEC `specs/2026-12-27-dsh-go-2.4.9.md`）；
  `sync-dist.sh` 重建 dist；`verify-site.mjs` 9 个作品 / dist / 直接下载 200、gh-proxy.com 9/9 可用、ghfast.top
  本机已知不可达保留节点；
  Qoder Sites actionId `e3794a4a-3904-4ff2-91de-76a34c6349dd`（prepare pending → 同参重试 written → publish）
  → `published: true` / `readiness: publication_completed` / `operation.state: succeeded`。
- 线上验收：`/` 200；线上 `site-data.js` 的 `dsh-go` 已为 `2.4.9 / 2026-12-27 / 2026-12-27T11:26:47Z / 274.6 MB /
  .../download/v2.4.9/dsh-go-v2.4.9-arm64.apk / releases/tag/v2.4.9`，notes 为 2.4.9 内容；GitHub 直链 200。
