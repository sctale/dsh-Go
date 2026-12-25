# SPEC：体验优化第 2 轮 —— 快捷面板（QuickPanel）同等待遇 + 被遮住聊天页停模糊

- 日期：2026-12-25
- 背景：用户反馈「软件体验和我们的一贯风格有点差距」；接上一轮会话抽屉优化，把同类的右侧快捷面板补齐，并让被面板遮住的聊天页玻璃也停下。
- 范围：Flutter 端（Android）；不改功能、不改协议、不改数据。

## 现状

- 右侧快捷面板（`QuickPanel`，从聊天页左滑/右侧边呼出）仍用 `SlidingGlass(tier: sheet)` 默认行为：停稳后整高 σ24 backdrop 模糊 + 停稳 120ms 玻璃渐入（上一轮只处理了左侧会话抽屉）。
- 上一轮的 `GlassBlurScope` 只挂 `_drawerOpen`：快捷面板打开时，被遮罩压暗的聊天页仍继续算毛玻璃。
- 聊天顶/底 `ProgressiveBlur` 不受 `GlassBlurScope` 影响，面板打开时仍会模糊。

## 改动

- [x] 1. `QuickPanel`：`SlidingGlass(..., blur: false)`（不再采样背景，改用不透明磨砂底并跳过玻璃渐入）；与 `SessionsDrawer` 浮层一致。
- [x] 2. `HomeShell`：新增 `_panelsOpen = _drawerOpen || _quickPanelOpen`（随两个 ValueNotifier 同步），`_SideParallax` 的 `covered` 改用它 → 抽屉或快捷面板打开时聊天页统一 `GlassBlurScope(suspended: true)`，关回恢复。
- [x] 3. `ProgressiveBlur`：`active` 增加 `!GlassBlurScope.suspendedOf(context)` —— 被面板遮住时不再叠加渐隐模糊。
- [x] 4. 版本名 `app/pubspec.yaml` 2.3.3 → **2.3.4**（`+1` 占位不动），为下一版发布做准备。
- [x] 5. 桌宠待机步进（用户选定方案 A）：`app/lib/ui/pets/pet_stage.dart` 的 `ambientIdle` 去掉 `isDesktop &&`，手机端待机 idle/sleeping 循环同样按 `minFrameMs` 120/200ms 步进（待机 20fps → 约 6.7fps、睡觉 5fps，周期时长不变）；顺手删掉不再使用的 `desktop/platform.dart` 导入。

## 验收

- [x] `flutter analyze --no-pub` → No issues found（179.4s）。
- [x] 相关测试 93 个全过（sliding_glass / glass_blur_scope / home_shell_perf / shell_logic / shell_geometry / quick_panel）；另 progressive blur 相关 51 个（chat_motion_chrome / motion_primitives / performance_state）全过。
- [x] arm64 release 重新构建并校验（见「验证记录」）。

## 本轮 Review 发现（未改，待定）

- ~~**桌宠待机持续渲染**~~（已按用户选定的方案 A 处理，见改动 5）：手机端桌宠 idle 循环（deepy-whale：48 帧 × 50ms = 20fps）在首页静止时也常驻出帧——实测 3 秒内 `scheduleFrame` ~30 次（干净测量 61 帧/3s ≈ 20fps）；把 `flutter.pet.pack` 设为 `none` 后同条件 3 秒 0 帧。桌面端已对 idle/sleeping 做步进限帧（`minFrameMs` 120/200ms，`ambientIdle` 带 `isDesktop &&`），手机端没开。候选：A) 手机端同样步进（20fps→约 6.7fps）；B) 无交互一段时间后暂停待机循环；C) 保持。
- 首次打开面板的一帧尖峰（首次绘制 + 字形缓存，debug 模拟器 150–200ms；第二次正常）——一次性成本，未处理。
- 其余（重玻璃观感、引导流程）属产品/视觉取舍，未改。

## 验证记录

- 测试命令：`flutter test test/theme/sliding_glass_test.dart test/theme/glass_blur_scope_test.dart test/shell/home_shell_perf_test.dart test/shell/shell_logic_test.dart test/shell/shell_geometry_test.dart test/shell/quick_panel_test.dart --no-pub` → 93 通过。
- `flutter test test/chat/chat_motion_chrome_test.dart test/common/motion_primitives_test.dart test/performance/performance_state_test.dart --no-pub` → 51 通过。
- 桌宠测试 `test/pets/pet_sprite_pause_test.dart test/pets/pet_stage_pause_gate_test.dart test/pets/pet_focus_background_test.dart --no-pub` → 16 通过；analyze（桌宠改动后）No issues found（59.0s）。
- arm64 release：`build-name 2.3.4`、`build-number 12250931`、`DSH_APP_VERSION=2.3.4+12250931` → 成功（构建 386s）。
  产物 `dsh-go-v2.3.4-arm64.apk`（288,216,844 字节，versionCode 12250931，SHA256 `097386801166d1a6faf50cf4fe209dd95e06bcdc26a5fab58a6d71b0ba2734c2`）；
  `check_apk_jni.py` 通过、apksigner v2 通过（Android Debug 证书）。
- `test/shell/home_shell_perf_test.dart` 新增用例「drawer and quick panel suspend the chat glass behind them」通过（该文件 4/4）。
