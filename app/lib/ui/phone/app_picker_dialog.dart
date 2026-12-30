// 应用的添加弹窗（应用名单与始终允许共用）：按应用名称搜索，也可直接输入完整包名。
// 列表来自原生 `installedApps`（桌面可启动应用）；旧版原生没有该接口时仍可手输包名。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../phone/phone_channel.dart';
import '../../state/phone_state.dart' show phoneChannelProvider;
import '../common/app_dialog.dart';
import '../common/list_page_row.dart';
import '../common/segmented_pill.dart';
import '../theme/app_icons.dart';

class PickedPhoneApp {
  const PickedPhoneApp(this.package, {this.rule, this.label});

  final String package;
  final AppRule? rule;
  final String? label;
}

Future<PickedPhoneApp?> showAppPickerDialog(
  BuildContext context, {
  bool pickRule = false,
  AppRule initialRule = AppRule.deny,
}) =>
    showAppDialog<PickedPhoneApp>(
      context: context,
      builder: (_) => _AppPickerDialog(pickRule: pickRule, initialRule: initialRule),
    );

class _AppPickerDialog extends ConsumerStatefulWidget {
  const _AppPickerDialog({required this.pickRule, required this.initialRule});

  final bool pickRule;
  final AppRule initialRule;

  @override
  ConsumerState<_AppPickerDialog> createState() => _AppPickerDialogState();
}

class _AppPickerDialogState extends ConsumerState<_AppPickerDialog> {
  final _query = TextEditingController();
  late AppRule _rule = widget.initialRule;
  PhoneInstalledApp? _selected;
  List<PhoneInstalledApp>? _apps;

  static final _pattern = RegExp(r'^[A-Za-z][\w]*(\.[A-Za-z][\w]*)+$');

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(phoneChannelProvider).installedApps().then((apps) {
      if (mounted) setState(() => _apps = apps);
    }));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<PhoneInstalledApp> get _matches {
    final query = _query.text.trim().toLowerCase();
    final apps = _apps ?? const <PhoneInstalledApp>[];
    if (query.isEmpty) return apps;
    return [
      for (final app in apps)
        if (app.label.toLowerCase().contains(query) || app.package.toLowerCase().contains(query)) app,
    ];
  }

  String? get _package {
    if (_selected case final app?) return app.package;
    final raw = _query.text.trim();
    return _pattern.hasMatch(raw) ? raw : null;
  }

  String? get _label {
    if (_selected case final app?) return app.label;
    final raw = _query.text.trim().toLowerCase();
    if (raw.isEmpty) return null;
    for (final app in _apps ?? const <PhoneInstalledApp>[]) {
      if (app.package.toLowerCase() == raw) return app.label;
    }
    return null;
  }

  void _select(PhoneInstalledApp app) {
    FocusScope.of(context).unfocus();
    setState(() => _selected = app);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final matches = _matches;
    final package = _package;
    // Rows never shrink below their 64 px two-line minimum; larger text scales grow them.
    final rowHeight = 64.0 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 4.0);
    return AlertDialog(
      title: Text(l10n.phoneAppRulesAdd),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('app-picker-search'),
              controller: _query,
              autofocus: true,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: l10n.phoneAppRulesSearch,
                hintText: l10n.phoneAppRulesSearchHint,
                prefixIcon: const Icon(AppIcons.search, size: 20),
              ),
              onChanged: (_) => setState(() {
                if (_selected != null) _selected = null;
              }),
            ),
            if (matches.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: (matches.length * rowHeight).clamp(0.0, 280.0).toDouble(),
                child: ListView.builder(
                  key: const ValueKey('app-picker-list'),
                  itemCount: matches.length,
                  itemBuilder: (context, index) {
                    final app = matches[index];
                    final selected = _selected?.package == app.package;
                    return ListPageRow(
                      key: ValueKey('pick-app-${app.package}'),
                      icon: AppIcons.allFeatures,
                      title: app.label,
                      subtitle: app.package,
                      chevron: false,
                      trailing: selected
                          ? Icon(AppIcons.selected, size: 20, color: theme.colorScheme.primary)
                          : null,
                      onTap: () => _select(app),
                    );
                  },
                ),
              ),
            ] else if (_query.text.trim().isNotEmpty && _apps != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  l10n.phoneAppRulesSearchEmpty,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            if (widget.pickRule) ...[
              const SizedBox(height: 16),
              Center(
                child: SegmentedPill<AppRule>(
                  expand: false,
                  segments: [
                    PillSegment(AppRule.deny, l10n.phoneAppRuleDeny),
                    PillSegment(AppRule.confirmEachStep, l10n.phoneAppRuleConfirm),
                  ],
                  selected: _rule,
                  onChanged: (rule) => setState(() => _rule = rule),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.commonCancel)),
        FilledButton(
          onPressed: package == null
              ? null
              : () => Navigator.pop(context, PickedPhoneApp(package, rule: widget.pickRule ? _rule : null, label: _label)),
          child: Text(l10n.commonAdd),
        ),
      ],
    );
  }
}
