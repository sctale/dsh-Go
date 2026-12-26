# SPEC：体验优化第 6 轮 —— 安装即精简 / 上游尾巴清理 / 启动懒构建（2.4.3）

- 日期：2026-12-26
- 背景：用户确认按上一轮建议做三项调整：① 安装即精简；② 上游尾巴清理；③ 启动懒构建 + 设置页瘦身。
- 范围：Flutter 端引导/默认值/设置/关于；不改引擎协议、不改品牌名与签名密钥。
- 默认值变化只影响「没有存过个人选择」的新安装或旧版默认；已显式开启/关闭过的值保持不动。

## 1. 安装即精简

- [x] 首次引导「要精简一点吗？」默认选中「精简」，第二页默认勾选全部四项
      （伙伴小屋 / 酒馆 / 桌宠 / 社区），用户可逐项取消或切回「完整」。
      - `app/lib/ui/onboarding/slim_step.dart`：`_slim = true`、`_away = {...SlimFeature.values}`，同步注释/图示。
      - 精简逻辑本身不变（`SlimModeController.set` 仅保存勾选项；保持默认全隐藏的首次体验）。
- [x] 匿名使用统计默认关闭，且关闭 = 完整关闭（不再保留 Android 基础日活上传）。
      - `app/lib/usage/usage_stats.dart`：默认 `enabled=false`（`UsageStatsState` 初值与 `_load` 缺省值）；
        `observesDaily` 需要 `collecting`；关闭时停止 v4 日活、v1、token/操作记录；
        `setEnabled(false)` 清空本地 v1/v4 账本并删除对应 prefs（含 `v4LedgerKey`）；
        `_load` 在关闭状态下清掉遗留 v1/v4 数据。
      - 多语言 `usageStatsAndroidFooter` 去掉「关闭后仅统计基础日活」表述，改为关闭后不再统计/上传；重新生成 l10n。
      - 相关注释（`usage_notice_row.dart`、`usage_stats_section.dart`、`usage_upgrade_notice.dart` 等）同步。
- [x] 桌宠默认不显示；始终 opt-in。
      - `app/lib/pets/pet_prefs.dart`：不再按 `performanceDefaultsProvider.petEnabled` 自动开默认宠；
        无显式选择时固定 `noPetId`；已显式选择的宠物（含内置/导入/不显示）保持；
        `adoptDefault()` 仍只在用户于引导中主动选择「桌宠与悬浮窗」时选默认宠。
      - `app/lib/performance/performance_policy.dart`：`petEnabled` 恒为 `false`（不再随档位自动开启桌宠）；
        相应测试断言更新。
      - `PetPrefs` 构造默认值保持（仅测试/固定夹具使用），生产入口由控制器初始化为 `noPetId`。

## 2. 上游尾巴清理

- [x] fork 构建（`DSH_SELF_UPDATE=false`）不再显示上游社区入口：
      - 设置首页「社区」行隐藏（`settings_screen.dart` 需 `inAppUpdateEnabled`）。
      - 功能目录（`feature_catalog.dart`）在 fork 构建同时移除 `forum`、`community`、`hive` 条目；
        非 fork 构建仍按精简模式只移除 `forum`/`community`。
      - 设置搜索中 `communityShown` 条件在 fork 构建下不可见
        （`settings_search_page.dart` 引入 `inAppUpdateEnabled`）。
- [x] 设置 → 关于在不能应用内更新时（fork 构建）提供纯跳转手动更新入口：
      - 新增 `update_config.dart` 的 fork 仓库常量与 `forkReleasesPage`（`sctale/dsh-Go` releases/latest）；
      - `app/lib/ui/update/update_tiles.dart`：`!checkable` 时渲染「打开发布页」（spot 仍用 `Spots.updateCheck`），
        点击用与关于页作者链接一致的打开浏览器/失败复制 URL 的回退逻辑（抽到公共 helper `openExternalLink`）；
        不再自动检查/下载/安装。
      - `app/lib/ui/settings/about_page.dart` 复用 `openExternalLink`。
- [x] Skydive 入口标注需 ChatGPT 付费账号：`phone_control_screen.dart` 的 `_SkydiveEntryCard`
      未登录状态副标题改为「需 ChatGPT 付费账号 · 点击进入实验室」，不改变功能。

## 3. 启动懒构建 + 设置页瘦身

- [x] `_DrawerOverlay`（首页会话抽屉 / 快捷面板）改为懒挂载：
      - 首帧不构建离屏的抽屉/快捷面板内容；
      - 首次打开（动画进度 >0 或 initiallyOpen）立即挂载；
      - 启动 300ms 后后台预热挂载，避免首次手势才开始构建；dispose 时取消定时器并移除监听。
      - QuickPanel/SessionsDrawer 的既有行为与 chatBuilder 不重建约束保持。
- [x] 设置页瘦身：fork 构建隐藏上游社区行/目录/搜索项；默认精简模式下设置首页与非核心入口随精简隐藏
      （桌宠、社区等），保留全部核心设置项与无插件时的原生项逻辑。

## 非目标

- 不改品牌名、图标、包名、签名密钥；不解绑 OpenAI Skydive 实现本身（保留入口并标注）；
  不改精简模式已有数据保留/恢复语义；不改引擎与流式协议；不改 2.4.0–2.4.2 已生效的性能优化。

## 验收

- [x] `flutter analyze --no-pub` 无问题。
- [x] 受影响测试更新并通过：onboarding（parallel_setup / local_optional）、usage（stats / ui / upgrade_notice / e2e）、
      pets / access / performance_state、update（ohos_notice_sheet / about_page / update_golden 非 golden 用例）、
      settings（index_sync / spots / search / spot_highlight）、home_shell_perf、features/reach_catalog 等；
      golden 基线按既有约定需在 Linux CI `--update-goldens`（本机记录为已知）。
- [x] 门禁：`l10n_merge.py --check`、`guide_sync.py --check`、`check_docs_hygiene.py` 通过。
- [x] 版本 2.4.3+1；arm64 release 构建（`DSH_SELF_UPDATE=false`）并校验 SHA-256 / aapt2 / apksigner / JNI。
- [x] 本地提交、push main、tag v2.4.3；GitHub Release 与工坊同步、线上验收；回填本 SPEC/review。

## 验证记录

- `flutter analyze --no-pub`：No issues found（增量 15.8s；首次 451.1s 仅发现 `update_tiles.dart` 相对导入错误，已修正）。
- Flutter 测试（本机 Windows；golden 基线需 Linux CI `--update-goldens`，另记录环境性失败）：
  - `performance_state_test` / `access_pet_default_test` / `parallel_setup_test` / `local_optional_test`：103 通过。
  - `usage/`：`usage_stats_test`、`usage_ui_test`（除 welcome golden）、`usage_upgrade_notice_test`（除 toast golden）、`usage_e2e_test` 全部非 golden 用例通过（56 通过 / 3 个 golden 像素 diff）。
  - `update/ohos_notice_sheet_test`、`settings/about_page_test`（含新增「无应用内更新时关于页纯跳转 Releases」用例）、`shell/home_shell_perf_test`（含新增首帧懒挂载+300ms 预热用例）通过。
  - `settings/index/index_sync_test`（桌宠页固定选择桌宠后 20 通过）、`spots_test`、`spot_highlight_test`、`settings_search_test`、`features/reach_catalog_test`、`state/workshop_dependencies_test`、`pets/`（除 golden 与 Windows 符号链接权限失败 2 例）、`update/`（除 golden 与已知 `update_discard_test` HTTP 超时）、`performance_ui_test`、`state/android_features_test`、`desktop_frame_test` 17 通过、`features/`（除 golden）通过。
  - `shell/quick_panel_test`、`shell_logic_test`、`root_gate_autostart_test`、`auto_resume_banner_test`、`page_transition_test`、`settings/quick_panel_settings_test` 通过；`settings/chat_suggestions_test` 为已知 Windows 滚动点击环境性失败。
  - `onboarding/onboarding_gate_test`、`parallel_setup_geometry_test`、`runtime_setup_diagnostics_test`、`runtime_setup_keep_test`、`setup_figure_test`：63 通过。
- 门禁：`l10n_merge.py --check`（114 parts / 11978 keys）、`guide_sync.py --check`（40 files）、`check_docs_hygiene.py` 全部通过。
- arm64 release（`build-name 2.4.3`、`build-number 12262055`、`DSH_APP_VERSION=2.4.3+12262055`、`DSH_SELF_UPDATE=false`，Gradle 356.8s）：
  `D:\V-Coding\dsh-Go\dsh-go-v2.4.3-arm64.apk`（287,928,944 字节 = 274.6 MB，versionName 2.4.3，versionCode 12262055，
  SHA256 `f6c2fc174714b3dd9da9d1c268913e7bb1bd6b321e9fd20684a7ca82cfa76103`）；
  `check_apk_jni.py` 通过、aapt2 `arm64-v8a`、apksigner v2 通过（Android Debug 证书 SHA-256 `99bf40…`，与 2.4.0–2.4.2 同证书，可直接覆盖升级）。

## 发布记录（2026-12-26）

- 代码提交 `55a4be283`（66 files），push `main`，tag `v2.4.3`。
- GitHub Release v2.4.3：`https://github.com/sctale/dsh-Go/releases/tag/v2.4.3`，资产 `dsh-go-v2.4.3-arm64.apk`
  （287,928,944 字节 = 274.6 MB，digest 同上），`publishedAt 2026-12-26T13:03:53Z`。
- 工坊：`sctale-workshop/site-data.js` 的 `dsh-go` 条目升 2.4.3（SPEC `specs/2026-12-26-dsh-go-2.4.3.md`）；
  `sync-dist.sh` 重建 dist；`verify-site.mjs` 9 个作品 / dist / 直接下载 200、gh-proxy.com 9/9 可用、ghfast.top
  本机已知不可达保留节点；
  Qoder Sites actionId `e76f4d3c-0120-4961-9a7f-a8e79e3702ba`（prepare pending → 同参重试 written → publish）
  → `published: true` / `readiness: publication_completed` / `operation.state: succeeded`。
- 线上验收：`/` 200；线上 `site-data.js` 的 `dsh-go` 已为 `2.4.3 / 2026-12-26 / 2026-12-26T13:03:53Z / 274.6 MB /
  .../download/v2.4.3/dsh-go-v2.4.3-arm64.apk / releases/tag/v2.4.3`，notes 为 2.4.3 内容；GitHub 直链 200（287,928,944 字节）。
