// Edge TTS 声音页：选其它音色与语速立即保存，并显示在朗读声音行里。

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/speech/speech_settings.dart';
import 'package:dsh_app/ui/companion/companion_voice_page.dart';
import 'package:dsh_app/ui/settings/voice_settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';

void main() {
  setUpAll(loadTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('picks another Edge voice and speed on the reading voice page', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(const CompanionVoicePage(shared: true)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(CompanionVoicePage)));

    final yunxi = find.byKey(const ValueKey('voice-edge-zh-CN-YunxiNeural'));
    expect(yunxi, findsOneWidget);
    await tester.ensureVisible(yunxi);
    await tester.tap(yunxi);
    await tester.pumpAndSettle();
    expect(container.read(speechVoiceSettingsProvider)?.edgeVoice, 'zh-CN-YunxiNeural');

    final rate = find.byKey(const ValueKey('voice-edge-rate'));
    await tester.ensureVisible(rate);
    await tester.tap(find.descendant(of: rate, matching: find.text('1.5×')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(container.read(speechVoiceSettingsProvider)?.edgeRate, 50);

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('speech_voice_v1') ?? '';
    expect(saved, contains('zh-CN-YunxiNeural'));
    expect(saved, contains('"edgeRate":50'));

    final l10n = lookupL10n(AppLocale.zhCN);
    expect(
      speechVoiceLabel(l10n, container.read(speechVoiceSettingsProvider)),
      '${l10n.companionVoiceEdge} · ${l10n.companionEdgeVoiceYunxi}',
    );
  });
}
