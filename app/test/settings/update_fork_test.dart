// Fork builds without in-app updates still answer the chat's 检查更新 action
// by opening the fork releases page instead of doing nothing.

import 'package:dsh_app/state/update_state.dart';
import 'package:dsh_app/state/star_prompt.dart' show starLinkOpenerProvider;
import 'package:dsh_app/ui/update/update_sheet.dart';
import 'package:dsh_app/update/version.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../chat/support/harness.dart';

class _Uncheckable extends AppUpdateController {
  @override
  AppUpdateState build() => const AppUpdateState(
    current: AppVersion(1, 0, 2, build: 42),
    installable: false,
    autoCheck: false,
  );
}

void main() {
  testWidgets('checkForUpdates without in-app updates opens the fork releases page', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      testApp(
        Consumer(
          builder: (context, ref, _) => Scaffold(
            body: TextButton(onPressed: () => checkForUpdates(context, ref), child: const Text('check')),
          ),
        ),
        overrides: [
          appUpdateProvider.overrideWith(_Uncheckable.new),
          starLinkOpenerProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
      ),
    );
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://github.com/sctale/dsh-Go/releases/latest')]);
  });
}
