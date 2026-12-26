# SPEC：体验优化第 4 轮 —— 键盘 insets 重建隔离 + 外壳/自适应去整块 MediaQuery 依赖（2.4.1）

- 日期：2026-12-26
- 背景：用户反馈「用起来还是卡顿，继续优化」。2.4.0 已默认关闭装饰效果并去掉开场动画/花哨入口，
  本轮针对交互路径上的重建风暴继续做减法。
- 范围：Flutter 端；不改功能/协议/原生业务代码。

## Review 发现（实测）

1. **键盘动画每帧重建整个聊天页**：Android 在键盘打开/关闭动画的每一帧都会更新 `viewInsets`
   （以及派生的 `padding`）。`ChatScreen.build` 直接依赖了 `MediaQuery.viewInsetsOf`
   （`Composer.linesFor(context)`、`keyboardInset: MediaQuery.viewInsetsOf(context).bottom`、
   `ChatChrome.typingOf(context)`）与 `MediaQuery.paddingOf`（`ChatHeader.heightOf` 经
   `headerHeightOf`），导致每帧重建 `ChatScreen → ChatChrome → ChatList → ChatHeader →
   Composer → PetStage/PetLayer → CustomScrollView` 整棵子树。
   - 诊断 Widget Test（10 轮对话、5 个 inset 步进）：**1953 次元素重建（约 390/帧）**；
     top：AnimatedSize/SmoothSize 各 65，RawGestureDetector/ScaleTransition 各 60，LayoutId 45，
     GlassSurface 30，Pressable/InkWell 等 30。
   - 真实 `HomeShell + ChatScreen` 组合：**2189 次 / 5 帧**。
   - 另：`ChatScreen` 的 `Scaffold(resizeToAvoidBottomInset: true)` 会把 body 的
     `viewInsets.bottom` 清零，所以不能简单把读取下放到 Scaffold 下面的 Builder（会读到 0，输入条
     的展开/收起逻辑失效）；必须由页面 State 从 `View` 读取并经 `ValueListenable` 交给输入条，
     不触发页面重建。
2. **HomeShell 随键盘重建 + 隐藏抽屉重复重建**：`_drawerWidth`/`_quickPanelWidth`/`_layout`/
   `_DrawerNoticeTheme` 读 `MediaQuery.paddingOf`（底部被键盘改变）→ HomeShell 每帧重建；
   HomeShell 每次 build 都新建两个 `SessionsDrawer`（常驻侧栏 + 浮层抽屉，`maintainState`
   离屏仍在）和 `QuickPanel`，把整份列表子树重新 build 一次。
3. **AdaptiveScaffold 整层重建**：`_frame` 用 `MediaQuery.of(context)` 取 `media` 再传给
   `_Column`/`_PanelColumn`，键盘每帧重建 Stack/Positioned 外壳。
4. **无条件预热渐进模糊着色器**：`AppBackdrop.initState` 与 `ChatHeader.initState` 都直接调用
   `ProgressiveBlur.warmUp()`（`FragmentProgram.fromAsset` 加载/编译），但 2.4.0 默认
   `progressiveBlur = false`，这份启动/首屏成本纯属浪费。
5. `ChatHeader`/`ChatChrome._HeaderAside` 读 `paddingOf(context).top` 取状态栏高度（顶部值不受
   键盘影响，但订阅了底部会变的 padding aspect）。

## 改动清单

- [x] 1. `app/lib/ui/chat/chat_chrome.dart`：新增 `ChatTypingScope`（InheritedWidget，只在
      `typing` 布尔翻转时通知）；`ChatChrome.typingOf` 优先读 scope，缺失时退回原 MediaQuery
      计算（测试/预览兼容）；`headerHeightOf`、`_HeaderAside` 顶栏高度改用 `viewPaddingOf().top`。
- [x] 2. `app/lib/app.dart`：MaterialApp builder 里计算 `typing = viewInsets.bottom > 0 &&
      size.height < WindowClass.compactHeight`，用 `ChatTypingScope` 包住页面（仍只有布尔变化才
      通知依赖方）。
- [x] 3. `app/lib/ui/chat/chat_screen.dart`：移除 `Composer.linesFor(context)` 与
      `keyboardInset: MediaQuery.viewInsetsOf(...)` 的页面级依赖；State 新增
      `_keyboardLive = ValueNotifier<double>`（逻辑 px），首次 `didChangeDependencies` 初始化、
      `didChangeMetrics` 更新、`dispose` 释放；Composer 改传 `keyboardInsetLive: _keyboardLive`。
      恢复普通 `bar: Composer(...)` 构造（不经 Builder）。
- [x] 4. `app/lib/ui/chat/composer.dart`：新增可选 `ValueListenable<double>? keyboardInsetLive`；
      `_inset`/`_lastInset` 统一静态与实时两种来源；`initState`/`didUpdateWidget`/`dispose` 维护
      监听；`_keyboardMoved(before, inset)` 由实时值驱动（展开/收起逻辑不变）；新增
      `Composer.linesForHeight(available, scaler)`，`linesFor(context)` 复用；`_maxLinesNow`
      在实时模式下按 `MediaQuery.sizeOf(context).height - _inset` 计算可见行数（build/测量处替换
      `widget.maxLines`）；键盘每帧只更新通知值，不重建输入条子树，只有展开态/行数真的变化才 setState。
- [x] 5. `app/lib/ui/chat/agent_chat_screen.dart`：外部 Agent 对话页同样接 `keyboardInsetLive`
      （`didChangeDependencies` 初始化、`didChangeMetrics` 更新、`dispose` 释放），去掉页面 build
      的 `MediaQuery.viewInsetsOf`/`Composer.linesFor` 依赖。
- [x] 6. `app/lib/ui/shell/home_shell.dart`：`_drawerWidth`/`_quickPanelWidth`/`AdaptiveLayout`/
      `_DrawerNoticeTheme` 改用 `viewPaddingOf`；把 `_sidebarDrawer`/`_overlayDrawer` 两个
      `SessionsDrawer` widget 缓存进 State 字段，HomeShell 重建时不再重建离屏列表。
- [x] 7. `app/lib/ui/shell/adaptive/adaptive_scaffold.dart`：`_frame` 不再读整块
      `MediaQuery.of`，只用 `viewPaddingOf` 的左右安全区；`_Column`/`_PanelColumn` 各自在 build 里
      读取 `MediaQuery.of(context)`（键盘 inset 仍传达到输入条）。
- [x] 8. `app/lib/ui/chat/chat_header.dart` / `app/lib/ui/theme/backdrop.dart`：顶部安全区改用
      `viewPaddingOf`；`ProgressiveBlur.warmUp()` 从 `initState` 移到 `didChangeDependencies`，
      仅在 `AppMotion.progressiveBlur(context)` 为真时预热一次。
- [x] 9. 版本：`app/pubspec.yaml` 2.4.1+1、`app/lib/state/app_info.dart` 默认值 2.4.1+1；
      `docs/guide/README.md`、`docs/guide/harmony/README.md` 版本行 2.4.1，并跑 `guide_sync.py`
      更新 `app/assets/skills/dsh-go-guide/`。
- [x] 10. 测试：
      - 新增 `app/test/chat/chat_keyboard_rebuild_test.dart`：模拟 App 根的 `ChatTypingScope`，对
        6 个键盘 inset 帧用 `debugOnRebuildDirtyWidget` 断言
        `ChatScreen / ChatChrome / ChatList / Composer / PetStage / PetLayer` 重建 0 次，
        `ChatHeader` ≤ 1 次（Scaffold body 尺寸变化的单次重建）。
      - `app/test/shell/home_shell_perf_test.dart` 新增「HomeShell does not rebuild the chat for
        keyboard inset frames」：键盘 `viewInsets` + 派生 `padding` 变化 5 帧，chatBuilder 调用数
        不增、`HomeShell` 重建 0 次。

## 非目标 / 尝试后回滚

- 曾尝试「无模糊时同时去掉玻璃阴影」（`GlassSurface.resolveFinish` 不发 shadows）：破坏既有
  约定测试 `dock_stack_test`「降透明仍保留阴影」（`..path(chrome.shadows...)`），已回滚，保持阴影。
- 未改流式 32ms 合并节流、Markdown 解析与行缓存策略（上游已有 work-count guard 测试守护；
  widget 测试中滚动首次进入新消息行约 20–40ms 为测试 VM/字体环境现象，未做高风险改动）。
- 未动引擎 / 原生 Kotlin/Swift/ArkTS；未动 l10n 文案键。

## 验收

- [x] `flutter analyze --no-pub` 无问题。
- [x] 关键测试通过：
      - `test/chat/chat_keyboard_rebuild_test.dart` 1 通过；
      - `test/shell/home_shell_perf_test.dart` 5 通过；
      - 键盘/输入条/几何批次（compact_composer / composer_keyboard_state / composer_keyboard /
        composer_geometry / chat_completion_anchor / chat_top_boundary /
        question_keyboard_visibility / slash_palette_dismiss / error_banner / shell home perf /
        parallel_setup_geometry）136 通过；
      - `test/chat/` 全量：2661 通过、188 失败均为既有 golden 基线差异与 Windows 环境用例
        （artifact 并发/超时、路径分隔符），非本轮改动；
      - `test/shell/` + `test/agents/agent_stop_button_test.dart` +
        `test/agents/agent_permissions_ui_test.dart` + `test/chat/chat_motion_chrome_test.dart` +
        `test/performance/performance_ui_test.dart`：259 通过（56 失败均为 golden）；
      - 最终批次（chat_keyboard_rebuild / composer_keyboard_state / composer_rebuild /
        compact_composer / chat_motion_chrome / agent_stop_button / agent_permissions_ui /
        home_shell_perf / shell/adaptive / performance_ui / theme）：362 通过（8 失败均为 golden）。
- [x] 仓库门禁：`l10n_merge --check`、`guide_sync --check`、`check_docs_hygiene` 通过。
- [x] 效果（诊断测试，键盘 5–6 步进）：聊天页关键子树（ChatScreen/ChatChrome/ChatList/Composer/
      PetStage/PetLayer）重建由 **每帧 ~390 次 → 0 次**；HomeShell 在键盘动画中重建 0 次、chatBuilder
      调用 0 次；剩余重建仅为 Scaffold 内部与 ChatList 因 body 真实缩放的布局重排。
- [x] arm64 release 2.4.1 构建与校验（见验证记录）。

## 验证记录

- analyze：`flutter analyze --no-pub` → No issues found（120.8s）。
- 测试：见上「验收」；所有失败均为已知 golden 像素基线（需在 Linux CI `--update-goldens`）与
  Windows 环境差异，与本轮改动无关。
- 版本一致性：`app/tool/guide_sync.py --check` 通过（40 files）；`l10n_merge --check`（114 parts,
  11978 keys）；`check_docs_hygiene` OK。
- arm64 release（`build-name 2.4.1`、`build-number 12261742`、`DSH_APP_VERSION=2.4.1+12261742`、
  `DSH_SELF_UPDATE=false`）：Gradle 325.3s 成功；产物 `D:\V-Coding\dsh-Go\dsh-go-v2.4.1-arm64.apk`
  （287,924,996 字节 = 274.6 MB，versionName 2.4.1，versionCode 12261742，
  SHA256 `27020ee1c7648cd6d692417b3fee82fa16fe79aa773da83f1859757d9a9e0111`）；
  `check_apk_jni.py` → APK JNI class definitions preserved；aapt2 `arm64-v8a`；apksigner v2 通过
  （Android Debug 证书 SHA-256 `99bf40…` 与 2.4.0 相同，可直接覆盖升级 2.4.0）。
- 模拟器冒烟（x86_64 AVD 安装同代码 `app-x64-release.apk`，写入 `onboarding_local_declined=true`
  偏好直达 HomeShell/ChatScreen 空闲态）：`DshLaunch: [dsh-app] launch: gone 2885 ms`（无开场动画）；
  点击输入框后 `dumpsys input_method` `mInputShown=true`，`input text hello` 后 EditText 文本为
  `hello`；全程 logcat 无 FATAL EXCEPTION / E/flutter。
