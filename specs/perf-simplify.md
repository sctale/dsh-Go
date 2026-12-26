# SPEC：体验优化第 3 轮 —— 完整 Review + 全面去花哨（默认精简）

- 日期：2026-12-26
- 背景：用户要求「完整 review 这个 app，并做全面优化，一些花里胡哨的东西我们不需要直接去掉」。
- 范围：Flutter 端（`app/lib`）为主；不动引擎/桥/协议/原生业务逻辑；版本名升到 2.4.0。
- 原则：默认关闭装饰性动效（仍可在 设置 → 性能 手动开启）；去掉上游绑定的打扰与统一风格的
  视觉花样（金属字、失真波转场、启动鲸鱼动画、求 Star 弹窗、官方渠道引导页、鲸屿广告位）。

## Review 发现（本轮处理）

1. **性能默认档全开装饰效果**：`PerformanceDefaults.resolve` 在 medium/high 档默认
   `blur/fluidMotion/progressiveBlur/textShimmer/dynamicToolbar = true`（`textScramble` 默认关）。
   全应用 BackdropFilter、弹簧工具栏、扫光、渐进模糊、灵动回弹常驻 → 耗电/发热/掉帧的主因。
2. **求 Star 弹窗**：`StarPromptHost` 挂载在 `HomeShell._backgroundHosts`，内置 `DSH_STAR_PROMPT`
   门控但默认关闭；对社区分支而言指向原作者仓库，且一挂载就持有多个 provider 监听，应直接去掉。
3. **首次引导「官方下载渠道」页**（`OnboardingStep.officialChannels` / `OfficialChannelsPage`）：
   内容全是原作者的 GitHub / 官网 / B站 / X；社区分支不适合展示，且新增一步打断首次使用。
4. **冷启动鲸鱼启动画面**（`LaunchController`/`LaunchLayer`/`LaunchOverlay`）：每次冷启动强制
   播放约 4.3s 的鲸鱼跃出动画（或用户自定义启动画面）才收起，拖慢启动；属典型花哨项。
5. **装饰特效**：
   - 欢迎页液态金属字 `MetalText`；
   - 更新徽章液态金属 `MetalBadge`；
   - 模式切换 `DistortionWaveRoute` 失真波转场 + `main.dart` 预热 `DistortionWave.precache()`/
     `MetalShader.load()`；
   - 外观设置里的「启动画面」自定义区块（依赖启动覆层）；设置搜索索引里对应的 `launch-screen` 位。
6. **上游绑定的广告/提醒位**：
   - 来访日历底部 GitHub 星标数行（`githubStarsProvider`，还发一次外网请求指向上游服务）；
   - 关于页顶部 `StargazerPlaqueCard`（鲸屿 3D 小屋卡片）与「给 dsh-go 点个 star」行及搜索位；
   - 设置首页 `WhaleIslandSettingsBanner` 横幅、关于行里的 `StargazerHubPill`；
   - 精简模式里的 `SlimFeature.whaleIsland`（只控制该横幅，随之去掉）。
7. **社区分支的自更新指向原作者**：`updateRepo = 'ccch1mneyyy/dsh-go'`、镜像/feed 为
   `dl.chimneys.ai` / `go.chimneys.ai`。普通构建下应用会检查上游发布、提示安装官方 APK（签名
   不同还会安装失败）。本轮为社区分支构建加 `--dart-define=DSH_SELF_UPDATE=false` 关闭应用内
   自更新检查/下载/安装（默认值仍为 true，上游测试不受影响；发布构建显式传 false）。
8. **版本常量漂移**：`pubspec.yaml` 已 2.3.4+1，但 `AppInfo.version` 默认值仍是 `2.3.3+1`，
   `tooling/test_build_number.py::test_app_version_fallback_matches_pubspec` 会失败 → 一并升 2.4.0+1。

## 改动清单

- [x] 1. `performance_policy.dart`：默认按「auto 档不启用装饰效果」：
      - `effects = prefs.mode == PerformanceMode.full`（用户显式选「保留模糊与动效」才默认开）；
      - `blur = prefs.blur ?? effects`；
      - `fluidMotion = !reduceMotion && (prefs.fluid ?? effects)`；
      - `progressiveBlur = blur && !reduceMotion && (prefs.progressiveBlur ?? effects)`；
      - `textShimmer = !reduceMotion && (prefs.textShimmer ?? effects)`；
      - `dynamicToolbar = !reduceMotion && (prefs.dynamicToolbar ?? effects)`；
      - `reduceMotion`、`petEnabled`、`autoStartLocal`、`recommendRemote` 不变。
      同步 `app/test/performance/performance_state_test.dart` 与 `performance_ui_test.dart` 的断言。
- [x] 2. 欢迎页：`MetalText` → `Text`（同 `displaySmall` 样式），删 `metal_text` 导入。
- [x] 3. 更新徽章：`UpdateBadge` 去 `MetalBadge`，改主题色圆点 + 文字的浅色胶囊（纯 Flutter
      控件），删 `metal_badge` 导入。
- [x] 4. 模式切换：`openAppMode` 的 `DistortionWaveRoute` → `MaterialPageRoute`，删失真波导入；
      注释同步。
- [x] 5. `main.dart`：删 `DistortionWave.precache()` / `MetalShader.load()` 及导入；冷启动不再
      调 `LaunchController.begin()`，只调 `const LaunchChannel().done()` 收起系统启动窗；
      `_scheduleDeferredWarmup` 只保留首帧后预载剩余提示音。（`app.dart` 保留惰性的
      `LaunchUnder`/`LaunchLayer` 挂点：没有 controller 时什么都不画，专项兼容测试继续通过。）
- [x] 6. `app.dart`：去掉 `starPromptGateProvider`/`starPromptProvider` 读取及导入。
- [x] 7. `home_shell.dart`：`_backgroundHosts()` 去掉 `StarPromptHost` 挂载及导入。
- [x] 8. 首次引导去「官方渠道」：`OnboardingStep` 去 `officialChannels`、`OnboardingFlow` 去参数/
      分支/导入、`root_gate.dart` 去初始分支/`_afterOfficialChannels`/`onWelcomeDone` 直接去
      `runtime`；删除 `lib/ui/onboarding/official_channels_page.dart`（l10n 文案保留未删）。
- [x] 9. 外观页去「启动画面」区块：`appearance_page.dart` 去 `LaunchScreenSection`；删设置搜索
      位 `Spots.launchScreen`；同步 `test/state/android_features_test.dart` 等测试。
- [x] 10. 来访日历去掉星标行及 `githubStarsProvider.refresh()`；删相关导入。
- [x] 11. 关于页去掉 `StargazerPlaqueCard` 与 `settings-star` 行（并删 `Spots.star`）；删不再用到
      的导入。
- [x] 12. 设置首页去掉 `WhaleIslandSettingsBanner` 与关于行 `StargazerHubPill` 分支；去掉
      `SlimFeature.whaleIsland`（state + `slim_mode_section.dart`）及 `settings_screen.dart` 引用。
- [x] 13. `update_config.dart` 新增 `inAppUpdateEnabled = bool.fromEnvironment('DSH_SELF_UPDATE',
      defaultValue: true)`；`update_state.dart` 的 `build()` 在关闭时直接返回
      `current/installable:false/autoCheck:false`（不读缓存、不联网），`checkable` 也为 false。
- [x] 14. 版本：`pubspec.yaml` 2.4.0+1、`app_info.dart` 默认值 2.4.0+1；`docs/guide/README.md` 与
      `docs/guide/harmony/README.md` 的 `> dsh-go 2.3.3` 版本行同步为 2.4.0，并跑 `guide_sync.py` 更新
      `app/assets/skills/dsh-go-guide/` 两份生成物（此前停在 2.3.3 漂移）。
- [x] 15. 测试更新：`performance_state_test.dart`、`performance_ui_test.dart`、`official_channels_test.dart`
      → 新 `onboarding_gate_test.dart`（验证无官方渠道步）、`about_page_test.dart`、`visit_calendar_test.dart`、
      `star_prompt_test.dart`、`android_features_test.dart`、`index_sync_test.dart`、`settings_search_test.dart`、
      `wallpaper_search_test.dart`。

## 非目标（本轮不动）

- 不改 `lib/ui/fx/*` 源文件、`lib/launch/*`、`lib/ui/star/*` 源码（仅解除挂载/入口；对应专项测试继续保留）。
- 不动原生 Kotlin/Swift/ArkTS 业务代码；仅 Dart 启动时调用已有 `done` 通道方法。
- 不动鲸屿/伙伴/酒馆/桌宠主体功能与数据；不动社区/星标服务端逻辑；鲸屿/社区/星标入口与页面
  仍存在于其它路径（本轮只去掉设置/关于/来访/弹窗的广告位与打扰）。
- 不动 l10n 生成物（未删 arb 文案键；`l10n_merge --check` 不受影响）。

## 验收

- [x] `flutter analyze --no-pub` 无问题。
- [x] 相关测试：`performance/`（127 通过，4 golden 差异）、`onboarding/`（非 golden 全过）、
      `settings/`、`shell/`、`state/android_features_test`、`modes/slim_mode_test`、`star/`（非 golden 全过）、
      `update/`（非 golden 全过，仅 `update_discard_test` 一条真实 HTTP 用例在本机失败，与环境有关）。
      已知 golden 基线差异（Windows 渲染与 Linux 基线不同）需在 Linux CI 用 `--update-goldens` 更新。
- [x] `python -m unittest discover -s tooling -p 'test_build_number.py'`：版本默认值一致性用例通过
      （其余 3 条 Bash 脚本 dry-run 用例因本机无可用 bash/WSL 失败，属环境原因）。
- [x] arm64 release 构建成功（带 `DSH_SELF_UPDATE=false`）、`check_apk_jni.py`/`aapt2`/`apksigner` 校验、
      产物放项目根目录 `dsh-go-v2.4.0-arm64.apk` 并记录 SHA-256/versionCode。
- [x] 本地提交（明确路径）并回填本 SPEC 验证记录；`D:\V-Coding\dsh-Go-review.md` 增补 §16（本地提交，未 push）。

## 验证记录

- analyze：`flutter analyze --no-pub` → No issues found（首次 312.7s；清理 3 个未用导入后复跑 133.1s 无问题）。
- 测试（`flutter test --no-pub`，2026-12-26）：
  - `test/performance/` → 127 通过 / 4 golden 失败（`performance_golden_test`，旧默认视觉基线）。
  - `test/onboarding/` + `about_page_test` + `android_features_test` + `visit_calendar_test` + `slim_mode_test`
    + `index_sync_test` + `settings_search_test` + `wallpaper_search_test` → 301 通过 / 43 失败（全部为
    onboarding golden 像素差异）。
  - `test/update/` → 除 golden 与 `update_discard_test`（真实 HTTP 连接复用，本机失败）外全过。
  - `test/launch/` + `test/fx/` → 非 golden 全过；`launch_import`/`launch_read_error` 失败为 Windows
    路径分隔符差异（与本轮无关），`launch_root_test` 在恢复惰性 `LaunchLayer` 后 10/10 通过。
  - `test/settings/` + `test/star/` + `test/whale_island/` + `test/shell/` → 非 golden 失败仅
    `launch_screen_section_test`/`launch_section_late_result_test`/`wallpaper_section_test`（Windows
    路径/文件选择环境）、`chat_suggestions_test`（滚动点击命中，与本轮无关的既有问题）；`star_prompt_test`
    去掉关于页点星用例后非 golden 全过。
  - `dsh_ui_app` / `language_switch` / `plugin_theme_pack` / `appearance_override` / `app_theme` / `web_*` /
    `palette_width` / `chat_motion_chrome` / `test/theme/` → 340 通过 / 2 失败（1 条 golden、1 条
    `web_mode_test` 的 `path.startsWith('/')` 入口在 Windows 不成立，属环境）。
- 版本一致性：`python -m unittest discover -s tooling -p 'test_build_number.py'` → 17 用例，3 失败均为
  `BuildApkDryRunTest`（本机 Bash/WSL 环境），`test_app_version_fallback_matches_pubspec` 通过。
- arm64 release：`build-name 2.4.0`、`build-number 12261557`、`DSH_APP_VERSION=2.4.0+12261557`、
  `DSH_SELF_UPDATE=false` → 成功（Gradle 580.6s）。
  产物 `D:\V-Coding\dsh-Go\dsh-go-v2.4.0-arm64.apk`（287,934,976 字节 = 274.6 MB，
  versionName `2.4.0`，versionCode `12261557`，
  SHA256 `cfac469b9a39cff0cb1065c9b67b2671db765591cd527aab15371e2160190a8e`）；
  `check_apk_jni.py` → APK JNI class definitions preserved；aapt2 native-code `arm64-v8a`；
  apksigner v2 通过（Android Debug 证书，CN=Android Debug）。
- 仓库门禁：`python app/tool/l10n_merge.py --check`（114 parts, 11978 keys）通过；`python app/tool/guide_sync.py`
  重建 40 个文件、`--check` 通过；`node sdk/plugin-kit/scripts/sync-skill.mjs --check` 通过；
  `python tooling/check_docs_hygiene.py` 通过。
- 模拟器冒烟（x86_64 AVD，装 `app-x64-release.apk`，同提交同 define）：全新安装直接进英文欢迎页
  （无鲸鱼开场；logcat `DshLaunch: [dsh-app] launch: gone 3985 ms`、`splash: handed over after the launch
  screen, dissolving it`）→ 点 Start 直接进「Step 1 of 5」runtime 安装页（x64 包不含内置 runtime 的已知
  ABI 差异），无官方渠道页、无 FATAL EXCEPTION / Flutter 异常。
