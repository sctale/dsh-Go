# SPEC：优化打开会话抽屉（左上角 ≡）时的卡顿

- 日期：2026-12-24
- 范围：Flutter 端（Android）会话抽屉的打开/关闭动画与渲染成本；不改功能、不改协议、不改数据。

## 目标

点击聊天顶栏左上角 ≡ 打开/关闭会话抽屉时减少掉帧与卡顿（重点：中端 Android 机）。

## 现状与根因（x64 debug 构建 + 模拟器实测，full 性能档 = 模糊 + 灵动动效）

- 打开抽屉本身不重建 `HomeShell` / `ChatScreen` / `SessionsDrawer` 等大子树（只 `DrawerSessionList` 因 TickerMode 翻转重建一次）。
- 一次「全关模糊」（`performance.blur=false`）的 A/B：抽屉滑入阶段（帧 4..15）raster 平均 **20.8ms → 13.3ms**（峰值 38.5 → 26.0ms），停稳后（帧 36+）**9.7ms → 6.3ms**。
  说明每帧重算的 `BackdropFilter`（聊天页顶栏/输入条的玻璃 + 停稳后抽屉自身的 σ24 整高模糊）是主要成本。
- 停稳时 `SlidingGlass` 还会跑 120ms 的玻璃渐入（打开 `BackdropFilter` + 填充从不透明 lerp 到 0.82/0.86 透明），约 7 帧整高模糊 + 整层重绘。
- `_DrawerOverlay` 每帧用 `AnimatedBuilder` 重建整个 `Stack`/`Positioned`/`GestureDetector`/`Visibility`/`Transform`，把不随进度变化的部分也每帧重建。

## 改动

- [x] 1. `SlidingGlass` 增加 `blur` 开关（`bool?`，null 保持原行为）；`SessionsDrawer` 的浮层抽屉传 `blur: false`：不再采样背后内容，静止也用既有 `fallbackFill`（不透明磨砂底，与「减少透明效果」同观感），并跳过停稳后的玻璃渐入（`_instant` 直接返回 true）。宽屏侧栏、`QuickPanel`、底部 sheet 不变。
- [x] 2. `_DrawerOverlay` 每帧只重建真正随进度变化的部分：遮罩颜色（`IgnorePointer` + `GestureDetector` + `ColoredBox`）与抽屉位置（`Visibility` + `Transform`）；`Stack` / `Positioned` 只在参数变化时重建。
- [x] 3. `GlassBlurScope`（`InheritedWidget` + `GlassSurface.resolveFinish(suspendBlur)`）：抽屉打开（`_drawerOpen` 为 true）时，`_SideParallax` 把聊天列包在 `GlassBlurScope(suspended: true)` 里，聊天页的毛玻璃件改用不透明磨砂底、不挂 `BackdropFilter`（只重建玻璃件，不重建聊天子树）；抽屉关回 0 时恢复。`resolveFinish(context)` 既有调用方（`dock_pill.dart`、测试）默认参数不变。
- [x] 4. 测试：`sliding_glass_test.dart` 补 `blur: false` 用例；新增 `test/theme/glass_blur_scope_test.dart`。

## 验收

- [x] `flutter analyze` 无新问题（No issues found，66.7s）。
- [x] `flutter test test/theme/sliding_glass_test.dart test/theme/glass_blur_scope_test.dart test/shell/home_shell_perf_test.dart test/shell/shell_logic_test.dart test/shell/shell_geometry_test.dart test/shell/quick_panel_test.dart` → **86 个用例全过**。
- [x] 重新构建 arm64 release APK（见下）。（见「验证记录」）

## 验证记录

**帧耗时（模拟器 x64 debug，host GPU；`measure_drawer.py` 通过 `DSH_FRAME` 日志采样）**

- 噪声说明：同一配置多次运行的滑入段（帧 4..15）raster 在 12.7–35ms 之间波动，且每隔几次会随机出现一帧 ~100ms 的 build/raster 尖峰（回退改动后的基线 APK 同样出现，属 debug JIT/主机调度噪声）；因此无法用模拟器数据给出可靠百分比。
- 稳态（帧 36+，抽屉停稳）：改动后 7.9 / 8.2 ms（两次），改前基线 8.4 / 8.6 ms（同一时段）与 9.7 ms（更早、环境更干净的一次）——与「去掉抽屉整高模糊」一致的小幅下降。
- 真机（用户手机）效果尚未实测；改动按机理去掉的是：滑入/停稳期间聊天页玻璃的每帧重算 + 抽屉停稳后的整高 σ24 模糊与 120ms 渐入。

**构建与校验（arm64 release）**

- `flutter build apk --release --flavor arm64 --target-platform android-arm64 --build-name 2.3.3 --build-number 12242245 --dart-define=DSH_APP_VERSION=2.3.3+12242245 --no-pub` → 成功（411s）。
- 产物已覆盖到项目根 `dsh-go-v2.3.3-arm64.apk`：288,212,436 字节，versionCode `12242245`，versionName `2.3.3`，SHA256 `3c7657f0…23408`。
- `python -I tooling/check_apk_jni.py` 通过；apksigner v2 通过（证书 `CN=Android Debug`，本机无 `key.properties` 的回落）；runtime 资产同上一版（从官方 v2.3.3 APK 提取，`check_runtime_bundle.py arm64` 通过）。

**已知影响 / 待办**

- 视觉变化（有意）：抽屉浮层改为不透明磨砂底（浅色 `mistLow` / 深色 `sheetDark`）；抽屉开着时，被遮罩压暗的聊天页玻璃也改为不透明磨砂底（顶栏 ≡/标题胶囊、模型胶囊、输入条等）；抽屉关闭后恢复毛玻璃。
- Golden 图：`app/test/shell/goldens/drawer*.png`（initiallyOpen 场景）会因上述视觉变化与 Linux CI 基准不一致，需在 Linux 环境用 `flutter test --update-goldens test/shell/shell_golden_test.dart` 重生成（本机 Windows 上这些 golden 在改动前就是红的，没法本地更新）。
- 真机体验（用户手机原版 vs 装上本项目构建的包）待用户确认。
