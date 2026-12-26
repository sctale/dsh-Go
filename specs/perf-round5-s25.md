# SPEC：体验优化第 5 轮 —— Galaxy S25 / One UI 9 针对性丝滑优化（2.4.2）

- 日期：2026-12-26
- 背景：用户手机为三星 Galaxy S25，系统 One UI 9.0，要求针对性优化让使用体验丝滑。
- 范围：Flutter 端 + Android 原生刷新率策略；不改协议/引擎业务逻辑。

## 针对性发现与取舍

1. **One UI 9 的自适应刷新与 auto 释放每 0.7s 切一次显示模式**
   - `RefreshRateService auto` 在每次动画/滚动停稳 0.7s 后把 `preferredDisplayModeId` 从最高档释放回 0，
     下一次触摸/动画再设回最高档。One UI 的 LTPO 自适应刷新（1–120Hz）本身就会按内容切刷新率，
     叠加 App 的 0↔最高档切换后，每次滚动开始/停顿都多做一次显示模式切换；在 S25 / One UI 9 上
     这类切换表现为起手或停顿处的顿挫。
   - 原生新增 `RefreshRatePolicy`：`Build.MANUFACTURER` 为 `samsung`（忽略大小写）时，`auto` 在前台
     保持最高刷新模式、退到后台才释放；`系统` 仍完全交给 One UI（想省电/自适应可手动选它）；
     其它厂商保持原 auto 行为（动画时最高、空闲 0.7s 释放）。
   - `applyRefreshRate` 记住上次写入的 surface 帧率，避免每次 `setFrameActive` 重复写
     `Surface.setFrameRate`；surface 重建/清理时重置。
2. **120Hz 下流式输出原先 31 次/秒**：`ChatController` 与 `AgentChatController` 的合批窗口固定 32ms。
   S25 在原生分级为 `high`，高 tier 改为 16ms（约 60 次/秒），文字增长更细；中/低端仍 32ms 省电。
3. **高 tier 流式底部跟随**：只有灵动档（`AppMotion.fluid`，2.4.0 默认关）才用 `_glide` 平滑跟随，
   关闭后新行按合批节奏整段挪动。高 tier 在未开启减少动画时启用 glide（指数逼近，~0.07s 时间常数，
   间隙 >240px 仍直接落位），120Hz 下每帧都在动；中低端与减少动画保持原样。
4. 上一轮的键盘重建隔离（`ChatTypingScope`、`keyboardInsetLive`、外壳 `viewPaddingOf`/抽屉缓存）
   对 One UI 9 的输入法动画同样生效，不再逐帧重建聊天页。

## 改动清单

- [x] `app/android/app/src/main/kotlin/.../runtime/RefreshRatePolicy.kt`（新增）：`wantsMax(mode, foreground,
      framesActive, vendor)`；Samsung auto 前台保持最高档。
- [x] `app/android/app/src/main/kotlin/.../MainActivity.kt`：`applyRefreshRate` 接入策略、记住
      `appliedSurfaceRate` 跳过重复 `setFrameRate`，surface 重建/清理时重置，注释同步。
- [x] `app/android/app/src/test/kotlin/.../runtime/RefreshRatePolicyTest.kt`（新增）：三组用例覆盖
      非三星 auto、三星大小写、系统/最高/后台。
- [x] `app/lib/performance/performance_policy.dart`：`PerformanceSnapshot.streamBatchWindow`
      （high → 16ms，其余 32ms）。
- [x] `app/lib/state/chat_state.dart`、`app/lib/state/agent_backend_state.dart`：流式合批改用
      `ref.read(performanceProvider).streamBatchWindow`；删除固定 32ms 常量。
- [x] `app/lib/ui/chat/chat_list.dart`、`app/lib/ui/chat/chat_row_list.dart`：高 tier（且未减少动画）
      启用 glide 跟随（`_fluid = AppMotion.fluid(context) || (highTier && !AppMotion.reduced(context))`）。
- [x] `app/test/performance/performance_state_test.dart`：新增 high/medium/low 的 `streamBatchWindow`
      断言。
- [x] 版本：`app/pubspec.yaml` 2.4.2+1、`app/lib/state/app_info.dart` 默认值 2.4.2+1；两份指南 README
      版本行 2.4.2 并 `guide_sync.py` 同步 `app/assets/skills/dsh-go-guide/`。

## 非目标

- 不改 Flutter 渲染后端（Impeller/Skia）与 Android `targetSdk`；不改签名密钥。
- One UI 开发者选项「应用兼容性策略」等系统开关无法由 App 控制；如仍被系统锁 60Hz，需用户在
  开发者选项关闭应用兼容性策略或在 设置 → 性能 → 刷新率 选「最高」（README/回复提示）。
- 上一轮已回滚的玻璃阴影改动不再尝试；未改流式 Markdown 缓存策略。

## 验收

- [x] Android JVM 单测：`gradlew :app:testArm64DebugUnitTest -x :app:compileFlutterBuildArm64Debug
      --tests io.github.ccch1mneyyy.dsh_app.runtime.RefreshRatePolicyTest` → BUILD SUCCESSFUL。
- [x] Flutter 测试：performance_state / stream_rebuild_guard / render_work_budget / scroll_settle /
      stream_motion / code_stream_highlight / markdown_blocks / turn_settle / agent_stop_button /
      agent_permissions_state → 101 通过。
- [x] `flutter analyze --no-pub` 无问题（355.1s）。
- [x] arm64 release 2.4.2 构建、校验与发布：
      - 本地提交 `948a3623a` push `main`，tag `v2.4.2`；
      - GitHub Release v2.4.2：`https://github.com/sctale/dsh-Go/releases/tag/v2.4.2`，资产 `dsh-go-v2.4.2-arm64.apk`
        （287,939,784 字节 = 274.6 MB，digest `sha256:d38ada7d…c543bd93`），`publishedAt 2026-12-26T11:09:55Z`；
      - 工坊 `site-data.js` 升 2.4.2（SPEC `sctale-workshop/specs/2026-12-26-dsh-go-2.4.2.md`），`sync-dist.sh` /
        `verify-site.mjs`（9 作品/dist/直链 200、gh-proxy.com 9/9；ghfast.top 本机已知不可达保留节点）；
        Qoder Sites actionId `7fb23eb9-e5bf-4b2d-a7b2-8b5d5b93759a` → `published: true` / `publication_completed`；
      - 线上验收：`/` 200，线上 `site-data.js` 的 `dsh-go` 为 `2.4.2 / 2026-12-26 / 2026-12-26T11:09:55Z / 274.6 MB /
        .../v2.4.2/dsh-go-v2.4.2-arm64.apk / releases/tag/v2.4.2`，notes 为 2.4.2 内容。

## 验证记录

- Android JVM 单测：`gradlew.bat :app:testArm64DebugUnitTest -x :app:compileFlutterBuildArm64Debug --tests io.github.ccch1mneyyy.dsh_app.runtime.RefreshRatePolicyTest` → `BUILD SUCCESSFUL`（3m14s）。
- Flutter：`flutter analyze --no-pub` → No issues found（355.1s）；测试批次 101 通过（见验收）。
- 门禁：`guide_sync.py --check`（40 files）通过；`check_docs_hygiene.py` OK。
- arm64 release（`build-name 2.4.2`、`build-number 12261902`、`DSH_APP_VERSION=2.4.2+12261902`、`DSH_SELF_UPDATE=false`，Gradle 306.2s）：`D:\\V-Coding\\dsh-Go\\dsh-go-v2.4.2-arm64.apk`（287,939,784 字节 = 274.6 MB，versionName 2.4.2，versionCode 12261902，SHA256 `d38ada7d5b00243ba050a3c8f6b5c8ae5f4f0b3138183a3b6a1dd654c543bd93`）；`check_apk_jni.py` 通过、aapt2 `arm64-v8a`、apksigner v2 通过（Android Debug 证书 SHA-256 `99bf40…`，与 2.4.0/2.4.1 相同，可直接覆盖升级）。
