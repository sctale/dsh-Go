# SPEC：精简外部 Agent 引擎，只保留内置 DSH（2.4.4）

- 日期：2026-12-26
- 背景：用户要求「现在有一堆的 AGENT 引擎，你只留一个 DSH 吧」。
- 范围：fork 发布构建（`DSH_SELF_UPDATE=false`，即 `dshOnlyAgents=true`）下隐藏并禁用所有外部 Agent 引擎（Claude Code、Codex、Antigravity、OpenCode、自定义 ACP 等）的发现、切换、安装与管理入口，聊天始终运行内置 DSH；默认开发/测试构建保留原有多引擎代码路径，避免无意义的大规模删除。
- 涉及文件：
  - `app/lib/update/update_config.dart`：新增 `dshOnlyAgents = !inAppUpdateEnabled`。
  - `app/lib/state/agent_backend_state.dart`：`dshOnlyAgents` 下 `AgentBackendChoiceController` 恒返回 null（忽略/不写外部引擎选择）、`StartupAgentController` 恒 null、`resolveInitialChoice`/`preload` 直接归 DSH、`activeAgentBackendProvider` 恒 null（不自动挑选 agents-only SSH 的外部引擎）。
  - `app/lib/state/agent_known_state.dart`：`dshOnlyAgents` 下 `knownAgentsFromBackends` 与 `KnownAgents` 均为空。
  - `app/lib/ui/remote/agents_page.dart`：DSH-only 分支不触发外部引擎扫描，页面仅保留模型渠道与「DSH · DSH Go 自带 · 使用中」一行（点击进入模型服务商/ProvidersPage），去掉扫描、外部引擎列表、默认启动项、更多 Agent、自定义 Agent、主机 Agent 卡片等。
  - `app/lib/ui/remote/agent_backend_section.dart`：DSH-only 分支只渲染「DSH」选中行，无检测/错误/管理入口。
  - `app/lib/ui/remote/agent_engine_bar.dart`：DSH-only 分支只显示单个 DSH 胶囊 + 管理入口，不读取外部引擎/扫描状态。
  - `app/lib/ui/chat/new_chat_options.dart`：DSH-only 分支不显示引擎选择项。
  - `app/test/agents/dsh_only_test.dart`（新增）：仅在 `--dart-define=DSH_SELF_UPDATE=false` 下运行，验证状态锁定 DSH、AgentsPage/AgentBackendSection/AgentEngineBar 仅显示 DSH。
  - 文档/版本：`README.zh.md`/`README.en.md` 与指南说明社区分支只保留 DSH？按最小化仅更新相关说明；版本 2.4.4+1；`docs/guide` 版本行同步。

## 非目标

- 不删除 `lib/ui/remote/agent_*`、`agent_chat_screen`、宿主 Agent 协议/客户端能力；保留代码以支持非 fork 构建与既有测试。
- 不改内置 DSH 模型渠道、模型服务商、Agent 预设/权限/子代理等功能（它们属于 DSH 自身）。
- 不改外部 Agent 的历史本地数据（仅不再展示/选择）。

## 验收

- [x] `flutter analyze --no-pub` 无问题。
- [x] 默认测试：`flutter test --no-pub test/agents/...` 相关既有测试不回归；新增 `dsh_only_test.dart` 在默认构建 skip。
- [x] fork 语义测试：`flutter test --dart-define=DSH_SELF_UPDATE=false test/agents/dsh_only_test.dart` 通过；确认状态不再选择外部引擎、UI 只有 DSH。
- [x] 版本 2.4.4+1；arm64 release 构建（`DSH_SELF_UPDATE=false`）校验。
- [x] 本地提交、push、tag v2.4.4；GitHub Release 与工坊同步、线上验收；回填 SPEC/review。

## 验证记录

- `flutter analyze --no-pub`：No issues found（183.7s）。
- `flutter test --no-pub test/agents/dsh_only_test.dart`：默认构建 2 个用例 skip（按设计保留原多引擎开发构建）。
- `flutter test --no-pub --dart-define=DSH_SELF_UPDATE=false test/agents/dsh_only_test.dart`：2 通过（状态锁定 DSH、AgentsPage/AgentBackendSection/AgentEngineBar 只显示 DSH）。
- 既有引擎相关测试回归：`drawer/agent_session_list_test`、`agents/agent_permissions_state_test`、`agents/agent_stop_button_test`、`desktop/desktop_agent_switch_test` 24 通过。
- 门禁：`l10n_merge.py --check`（114 parts / 11978 keys）、`guide_sync.py --check`（40 files）、`check_docs_hygiene.py` 通过。
- arm64 release（`build-name 2.4.4`、`build-number 12262124`、`DSH_APP_VERSION=2.4.4+12262124`、`DSH_SELF_UPDATE=false`，Gradle 344.8s）：
  `D:\V-Coding\dsh-Go\dsh-go-v2.4.4-arm64.apk`（287,872,492 字节 = 274.5 MB，versionName 2.4.4，versionCode 12262124，
  SHA256 `07281ec3918b5320b85a17e06311b9030aa9f15808c935ba3fbfe5b0cd62f00c`）；`check_apk_jni.py` 通过、
  aapt2 `arm64-v8a`、apksigner v2 通过（Android Debug 证书 SHA-256 `99bf40…`，与 2.4.0–2.4.3 同证书，可直接覆盖升级）。

## 发布记录（2026-12-26）

- 代码提交 `a48974246`（17 files），push `main`，tag `v2.4.4`。
- GitHub Release v2.4.4：`https://github.com/sctale/dsh-Go/releases/tag/v2.4.4`，资产 `dsh-go-v2.4.4-arm64.apk`
  （287,872,492 字节 = 274.5 MB，digest `sha256:07281ec3…cd62f00c`），`publishedAt 2026-12-26T13:32:20Z`。
- 工坊：`sctale-workshop/site-data.js` 的 `dsh-go` 条目升 2.4.4（SPEC `specs/2026-12-26-dsh-go-2.4.4.md`）；
  `sync-dist.sh` 重建 dist；`verify-site.mjs` 9 个作品 / dist / 直接下载 200、gh-proxy.com 9/9 可用、ghfast.top
  本机已知不可达保留节点；
  Qoder Sites actionId `c694f305-6eaa-41f4-adce-9c2c33002537`（prepare pending → 同参重试 written → publish）
  → `published: true` / `readiness: publication_completed` / `operation.state: succeeded`。
- 线上验收：`/` 200；线上 `site-data.js` 的 `dsh-go` 已为 `2.4.4 / 2026-12-26 / 2026-12-26T13:32:20Z / 274.5 MB /
  .../download/v2.4.4/dsh-go-v2.4.4-arm64.apk / releases/tag/v2.4.4`，notes 为 2.4.4 内容；GitHub 直链 200（287,872,492 字节）。
