# AGENTS.md

dsh-Go：Flutter UI + Dart 客户端 + 补丁 DSH 引擎；Android(PRoot/Kotlin) · iOS(NodeMobile/Swift) · 鸿蒙(Node/ArkTS)。
**入口**：架构 [`docs/architecture.md`](docs/architecture.md) · 检查 [`CONTRIBUTING.md`](CONTRIBUTING.md) · 平台 [`app/ios/README.md`](app/ios/README.md) / [`app/ohos/README.md`](app/ohos/README.md)。

## Agent 开工流

1. **查图再读码**：看 `docs/architecture.md` §3 垂线表直达 UI/State/Client/Bridge/原生入口，只读目标源码与测试；**源码与测试为真源**，不翻旧稿。
2. **定 Non-goals**：最小改动；不重构无关代码、不手改生成物、不加无触发条件防御。
3. **联动验真**：跑垂线验证；改目录、通道、协议或生成链同步 `docs/architecture.md`，跑 `python3 tooling/check_docs_hygiene.py`。

## 高频验证（CI 看 `.github/workflows/ci.yml` `CI OK`，不代真机）

| 改动面 | 命令 |
|---|---|
| Flutter | `(cd app && flutter analyze && flutter test)` |
| Dart 包 | `(cd packages/<dsh_client\|dsh_remote\|dsh_tavern> && dart analyze && dart test)` |
| 桥/补丁 | `node --test runtime/tests/*.test.mjs` · `python3 -I runtime/tests/test_patch_dsh.py` |
| 插件 SDK | `(cd sdk/plugin-kit && npm test)` |
| 生成/门禁 | `python3 app/tool/l10n_merge.py --check && python3 app/tool/guide_sync.py --check && python3 app/tool/make_replay_viewer.py --check && node sdk/plugin-kit/scripts/sync-skill.mjs --check && python3 tooling/check_docs_hygiene.py` |
| Fork 门禁 | `bash tooling/check-fork.sh`（固定 `DSH_FORK=true` / `DSH_SELF_UPDATE=false`；`FLUTTER` 可指定 flutter 路径；本分支未启用 GitHub Actions） |
| iOS 通道 | `python3 -B tooling/ios/test-channel-contract.py` |
| 鸿蒙 | `tooling/ohos/check-arkts.sh --sdk <SDK> --hms-stubs` · `bash tooling/ohos/run-gates.sh --config <in.json> --out <dir>` |

## 上游基线与跟进（重要）

- 本 fork 基于上游 [`ccch1mneyyy/dsh-Go`](https://github.com/ccch1mneyyy/dsh-Go) **v2.3.3**（commit `da15c4d81`）定制；`upstream` remote 已指向上游。本地 `2.x` 是本 fork 自己的版本线，不代表上游版本。构建默认 fork 行为（`app/lib/update/update_config.dart`：`DSH_FORK=true`、关闭应用内更新、只保留内置 DSH 引擎）；只有显式 `--dart-define=DSH_FORK=false` 才构建上游行为。
- **只按需部分移植上游改动，不整包合并**：上游 v2.4.0（tag `89e66cfa3`，2027-01-01）已评估：移植 `8d197d8a9`（移动端长任务/安装/后台恢复时的本机引擎重启修复，见 `specs/2.5.3-upstream-2.4.0-followup.md`、review §28），其余不跟进；后续上游提交继续逐项评估。注意上游也占用了 `v2.4.0` tag，本地 tag 指向 fork 提交，不要用上游 tag 覆盖本地 tag。
- **上游发布重要新功能 / 修复时，要评估是否跟进**：先 `git fetch upstream --tags`，对照基线 `da15c4d81..upstream/main`（或上游新 tag）的提交与 Release 说明，梳理收益、与本地定制的冲突和迁移成本，向用户给出「跟进 / 部分移植 / 暂不跟进」的评估结论后再动手；不要静默合并上游改动。
- 确认跟进后，快进 `origin/main` 再建隔离分支 cherry-pick 上游提交（只摘需要的提交或单点修复），保留本地定制（默认精简去花哨、关闭应用内自更新与默认关统计/桌宠、只保留内置 DSH 引擎、朗读默认 Edge TTS 晓晓、S25 高刷优化、应用名单按名称搜索等），写 `specs/` SPEC 并走完整验证/发布流程；完成后把本次移植的上游提交记录到本节与 `specs/`。

## 发布（本 fork 约定：改完直接发布，无需再问）

用户已明确授权：**dsh-Go 每次改动完成并验证后直接发布，不再逐次询问**（2026-12-26 起；仅限本仓库，其它项目仍需先确认）。每次发布按序执行：

1. 按改动升版本号（`app/pubspec.yaml` 与 `app/lib/state/app_info.dart` 默认值一致；同步 `docs/guide/README.md`、`docs/guide/harmony/README.md` 版本行并跑 `python3 app/tool/guide_sync.py`），在 `specs/` 记本轮 SPEC，跑 `flutter analyze`、受影响测试与门禁。
2. 本地提交用 `git -c user.name=sctale -c user.email=18475722+sctale@users.noreply.github.com commit`（只列明确路径，禁 `git add .`/`-A`），push `main` 与 tag `v<版本>` 到 `origin`（`sctale/dsh-Go`）。
3. 构建 Android arm64 release：`--dart-define=DSH_APP_VERSION=<版本>+<build-number>`、**`--dart-define=DSH_FORK=true`**、**`--dart-define=DSH_SELF_UPDATE=false`**（`tooling/build-apk.sh` 已默认带入）；产物放项目根 `dsh-go-v<版本>-arm64.apk`；校验 `python -I tooling/check_apk_jni.py`、aapt2 的 versionName/ABI、apksigner v2、SHA-256。
4. `gh release create v<版本>` 上传 APK 并写说明（注明 debug 签名、与上一版同证书、关闭应用内自更新），回读 `publishedAt` 与资产信息。
5. 按 `sctale-workshop-publish` 同步 `D:\V-Coding\sctale-workshop`：更新 `site-data.js` 的 `dsh-go` 条目与 `specs/` 记录，`sync-dist.sh`、`verify-site.mjs`（`ghfast.top` 本机不可达为已知，保留两条镜像）；Qoder Sites `prepare_site`/`publish_site`/`get_publish_status`/`show_publish_confirmation`，并验收线上首页 200、线上 `site-data.js` 的版本与新直链。
6. 回填 SPEC/review 的发布记录；最终回复给公开地址与 `deliveryMarkdown`（原样单独一行）。

改品牌名、更换签名密钥等非日常发布决策仍先问用户；发布过程失败或未验证项照常如实报告。

## 硬红线

- **禁外部 PR（最高）**：不收/不合外部 PR，关闭并引导开 Issue（`.github/workflows/pr-gate.yml`）；未要求不建 PR。
- **源码与生成物**：禁手改 `app/build/`、`.dart_tool/`、`app/lib/l10n/gen/`、`app/assets/skills/*`、`sdk/plugin-kit/types/`、`replay_viewer.g.dart`；改 `app/lib/l10n/parts/*_zh.arb` 与 `*_en.arb`、`docs/guide/`（含 `harmony/`）、`sdk/plugin-kit/skill/` 跑生成器；`runtime/patches/` 同步 `pins.json`（含 `targetSets`）；`README`/`CONTRIBUTING`/`SECURITY` 中英同步。
- **协议与危险操作**：改客户端/桥/插件查对端兼容；删会话/权限/凭据以 Host 为准，失败给稳定错误码不吞错。
- **三端与真机**：Android 操控/PRoot/直启/更新须真机，缺引擎写「未运行」；iOS 通道核 `tooling/ios/CHANNEL_COVERAGE.md`；鸿蒙同 UI 优先，专属判 `operatingSystemProvider == 'ohos'`（非 `androidSystemFeaturesProvider`），不改 Android 字节，严写 ArkTS，HMS/后台/语音/卡片须真机。
- **凭据隐私**：禁录/显/入库密钥/token/cookie/`DSH_OHOS_SIGN`；诊断包外发人工复核。
- **Git 安全**：快进 `origin/main` 建隔离分支，不动他人改动；只暂存明确路径（禁 `git add .`/`-A`）；未要求不 commit/push/tag/发版或 force push `main`；合后清工作树/分支并快进主树。

## 工程品味与防腐烂

- **严禁过度防御与伪严谨**：类型或上层已保证的内部路径直接信任，不层层加空值兜底、假 fallback、重试或多余状态机；**不脑补需求外的严苛条件校验、硬范围截断或“以防万一”的健壮性护栏**，只在真实外部边界（用户输入/网络/原生通道/I/O/安全边界）做最小明确处理；状态标记写清置位/清除。
- **严防文件膨胀，写短直代码**：新逻辑不往已有巨型大文件里硬塞，按职责自然拆小（也禁造无意义空壳抽象）；先做最短能跑通的直路，不加需求外开关、不造台账/清单/报告、不建并行目录；读真实输出定根因（冲突从红线）。
- **文档准入**：废除单补丁建 `docs/maintenance/` 合同（写测试头注释 + Commit/PR）；禁交过程报告/日记/波次笔记（草稿放 `.harness-tmp/` 或合前删）；`docs/design/` 长期稿登记进 `docs/architecture.md`（鸿蒙进 `docs/design/harmonyos/README.md`）。
- **注释**：只写 Why/不变量/坑点；禁 What 复述、波次号（`Pro`/`W17`/`STAGE*`/`Phase`/`CR-*`）与死链。

## 技能

[pr](.agents/skills/pr/SKILL.md) · [review](.agents/skills/review/SKILL.md) · [flutter-motion](.agents/skills/flutter-motion/SKILL.md) · [bug](.agents/skills/bug/SKILL.md) · [audit](.agents/skills/audit/SKILL.md) · [vuln-check](.agents/skills/vuln-check/SKILL.md)（`CLAUDE.md` 软链指向此文件）
