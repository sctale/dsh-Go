# SPEC：应用名单 / 始终允许按应用名称搜索添加（2.4.6）

- 日期：2026-12-26
- 背景：用户截图反馈手机操控「应用名单」里添加应用的弹窗只能手输包名，「规则的添加应用最好是能直接输入APP名称搜索，输入包名太复杂了」。
- 目标：添加应用改为搜索框输入应用名称（显示已安装且可启动的应用：名称 + 包名），点选后直接添加；仍兼容手输完整包名（名称搜不到或旧版原生时）。
- 范围：Android 原生新增可启动应用列表通道；Dart 新增 `PhoneChannel.installedApps()`；应用名单与始终允许共用新弹窗；不改规则判定/存储逻辑。

## 实现

- 原生 `app/android/app/src/main/kotlin/.../phone/PhoneAppInfo.kt`：新增 `launchable(ctx)`，查询 `ACTION_MAIN + CATEGORY_LAUNCHER`，排除自身包、按包名去重、按名称忽略大小写排序，返回 `[{package, label}]`；30 秒内存缓存，旧方法 `read` 保留。
- 原生 `PhonePlugin.kt`：MethodChannel 新增 `"installedApps"` → `PhoneAppInfo.launchable(appContext)`。
- `app/lib/phone/phone_channel.dart`：新增 `PhoneInstalledApp(package, label)`；`installedApps()` 调用原生并解析，`MissingPluginException`/`PlatformException` 返回空列表（旧原生仍可手输包名）。
- `app/lib/ui/phone/app_picker_dialog.dart`（新增）：共用添加弹窗 `showAppPickerDialog(context, pickRule:, initialRule:)`：
  - 搜索框（`app-picker-search`）按名称或包名过滤已安装应用，列表行显示名称+包名（`pick-app-<package>`），点选高亮；无匹配时提示可输入完整包名；
  - 选中应用或输入合法完整包名后「添加」按钮可用；
  - `pickRule=true`（应用名单）时下方保留 不碰 / 每步确认 分段选择；始终允许页不显示规则选择。
- `app_rules_page.dart` 与 `always_allow_page.dart`：移除各自旧的 `_AddAppDialog`，改用 `showAppPickerDialog`。
- 文案：`phone_{zh,en,es,ja,ko,ru}.arb` 新增 `phoneAppRulesSearch`（搜索应用）、`phoneAppRulesSearchHint`（输入应用名称或包名）、`phoneAppRulesSearchEmpty`（没有匹配的应用，可直接输入完整包名）；`phoneAppRulesAddHint` 改为按应用名称搜索；重新生成 l10n。
- 测试：`FakePhoneNative` 支持 `installedApps`（淘宝 / 微信 / 支付宝）；`phone_pages_test.dart` 新增按名称搜索淘宝并添加的用例（并保留旧的手输包名用例）；`phone_always_allow_test.dart` 新增按名称搜索微信并添加的用例。
- 文档与版本：`docs/guide/{README.md,harmony/README.md,zh/04-phone-control.md,en/04-phone-control.md}` 更新添加应用说明与版本 2.4.6；`guide_sync.py` 同步生成。

## 非目标

- 不申请 `QUERY_ALL_PACKAGES` 等新权限；仅使用原有 launcher intent 查询。
- 不增加应用图标/搜索历史/排序切换；不修改规则匹配与原生执行逻辑；不涉及 iOS/鸿蒙原生实现（Dart 层对无接口返回空列表，可手输包名）。

## 验收

- [x] `flutter analyze --no-pub` 无问题。
- [x] `test/phone/phone_pages_test.dart`、`test/phone/phone_always_allow_test.dart` 共 31 项通过。
- [x] 门禁：`l10n_merge.py --check`、`guide_sync.py --check`、`check_docs_hygiene.py` 通过。
- [x] 版本 2.4.6+1；arm64 release 构建校验（含 Kotlin 编译）；提交/推送/tag v2.4.6；GitHub Release 与工坊同步、线上验收；回填 SPEC/review。

## 验证记录

- 应用名称搜索实现与测试：`flutter test --no-pub test/phone/phone_pages_test.dart test/phone/phone_always_allow_test.dart` → 31 通过（含按名称筛选、选中添加、手输包名旧用例）。
- `flutter analyze --no-pub`：No issues found（10.7s）。
- 全量 `test/phone`：1241 通过、52 跳过；79 项失败均为本机 Windows 已知环境/基线问题（`phone_golden_test` 30、`dnd_mode_golden_test` 44、`phone_floating_bar_test` 4 为 Linux CI golden 像素基线；`phone_self_check_test` 1 为 Windows 路径分隔符期望），与本次无关。
- 门禁：`l10n_merge.py --check`（114 parts / 11983 keys）、`guide_sync.py --check`（40 files）、`check_docs_hygiene.py` 通过。
- arm64 release（`build-name 2.4.6`、`build-number 12262347`、`DSH_APP_VERSION=2.4.6+12262347`、`DSH_SELF_UPDATE=false`，Gradle 157.5s；首轮 Kotlin 排序泛型编译失败，改为 `compareBy<Pair<String, String>> { it.second.lowercase() }.thenBy { it.first }` 后成功）：
  `D:\V-Coding\dsh-Go\dsh-go-v2.4.6-arm64.apk`（287,903,164 字节 = 274.6 MB，versionName 2.4.6，versionCode 12262347，
  SHA256 `aea7a001635be481f5b959e96b0044702b2a5efc0514c3cdf9ea87382eb2813c`）；`check_apk_jni.py` 通过、
  aapt2 `arm64-v8a`、apksigner v2 通过（Android Debug 证书 SHA-256 `99bf40…`，与 2.4.0–2.4.5 同证书，可直接覆盖升级）。

## 发布记录（2026-12-26）

- 代码提交 `52c4ae3fa`（39 files），push `main`，tag `v2.4.6`。
- GitHub Release v2.4.6：`https://github.com/sctale/dsh-Go/releases/tag/v2.4.6`，资产 `dsh-go-v2.4.6-arm64.apk`
  （287,903,164 字节 = 274.6 MB，digest `sha256:aea7a001…7eb2813c`），`publishedAt 2026-12-26T15:57:30Z`。
- 工坊：`sctale-workshop/site-data.js` 的 `dsh-go` 条目升 2.4.6（SPEC `specs/2026-12-26-dsh-go-2.4.6.md`）；
  `sync-dist.sh` 重建 dist；`verify-site.mjs` 9 个作品 / dist / 直接下载 200、gh-proxy.com 9/9 可用、ghfast.top
  本机已知不可达保留节点；
  Qoder Sites actionId `f54f04cf-24b5-49a8-8ed4-f859f948b119`（prepare pending×2 → 同参重试 written → publish）
  → `published: true` / `readiness: publication_completed` / `operation.state: succeeded`。
- 线上验收：`/` 200；线上 `site-data.js` 的 `dsh-go` 已为 `2.4.6 / 2026-12-26 / 2026-12-26T15:57:30Z / 274.6 MB /
  .../download/v2.4.6/dsh-go-v2.4.6-arm64.apk / releases/tag/v2.4.6`，notes 为 2.4.6 内容；GitHub 直链 200。
