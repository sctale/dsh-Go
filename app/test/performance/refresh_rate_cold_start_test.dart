// Cold start: the stored refresh-rate choice is read before the service starts,
// so saving 「系统」 never asks the panel for its fastest mode on launch.

import 'package:dsh_app/app.dart';
import 'package:dsh_app/performance/performance_state.dart';
import 'package:dsh_app/performance/refresh_rate.dart';
import 'package:dsh_app/state/locale_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

class _Language extends AppLanguageController {
  _Language(this.language);
  final AppLanguage language;
  @override
  AppLanguage build() => language;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a saved 系统 mode is the first mode sent on launch', (tester) async {
    SharedPreferences.setMockInitialValues({'performance.refresh_rate': 'system'});
    final modes = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(RefreshRateService.channel, (call) async {
      if (call.method == 'setRefreshRateMode') {
        modes.add((call.arguments as Map<Object?, Object?>)['mode'] as String);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(RefreshRateService.channel, null));
    RefreshRateService.instance.resetForTest();
    addTearDown(RefreshRateService.instance.resetForTest);

    final channel = FakePerformanceChannel(Future.value(snapshot(DeviceTier.high)));
    final container = ProviderContainer(
      overrides: [
        performanceChannelProvider.overrideWithValue(channel),
        appLanguageProvider.overrideWith(() => _Language(AppLanguage.zh)),
        noUiJson,
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await channel.events.close();
    });
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const DshApp(home: SizedBox.shrink())));
    await tester.pumpAndSettle();
    expect(modes, ['system']);
  });
}
