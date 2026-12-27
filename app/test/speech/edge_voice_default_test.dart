// 朗读的声音 defaults to the built-in Edge TTS (Xiaoxiao), and an old
// phone-voice (system) choice migrates to it once.

import 'package:dsh_app/companion/companion_voice_source.dart';
import 'package:dsh_app/companion/edge_tts.dart' show edgeRates, edgeVoice, edgeVoices;
import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/speech/speech_settings.dart';
import 'package:dsh_app/ui/settings/voice_settings_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a fresh install reads aloud with built-in Edge TTS (Xiaoxiao)', () async {
    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final settings = await c.read(speechVoiceSettingsProvider.notifier).ready();
    expect(settings.source, CompanionVoiceSource.edge);
    expect(settings.configured, isTrue);
    expect(edgeVoice, 'zh-CN-XiaoxiaoNeural');
  });

  test('a saved phone-voice choice migrates to Edge once; choosing it later sticks', () async {
    SharedPreferences.setMockInitialValues({
      'speech_voice_v1': '{"source": "system"}',
    });
    final first = ProviderContainer();
    addTearDown(first.dispose);
    final migrated = await first.read(speechVoiceSettingsProvider.notifier).ready();
    expect(migrated.source, CompanionVoiceSource.edge);

    // Select the phone voice after the one-time migration.
    await first.read(speechVoiceSettingsProvider.notifier).update(
      migrated.copyWith(source: CompanionVoiceSource.system),
    );
    final second = ProviderContainer();
    addTearDown(second.dispose);
    final kept = await second.read(speechVoiceSettingsProvider.notifier).ready();
    expect(kept.source, CompanionVoiceSource.system);
  });

  test('an explicit custom/DeepSeek voice is not migrated', () async {
    SharedPreferences.setMockInitialValues({
      'speech_voice_v1': '{"source": "openai", "openaiBase": "https://example.test/v1"}',
    });
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final settings = await c.read(speechVoiceSettingsProvider.notifier).ready();
    expect(settings.source, CompanionVoiceSource.openai);
    expect(settings.openaiBase, 'https://example.test/v1');
  });

  test('the reading-voice row names Edge TTS and its voice', () {
    final l10n = lookupL10n(AppLocale.zhCN);
    expect(
      speechVoiceLabel(l10n, const CompanionVoiceSettings(source: CompanionVoiceSource.edge)),
      '${l10n.companionVoiceEdge} · ${l10n.companionEdgeVoiceXiaoxiao}',
    );
    expect(l10n.companionVoiceEdge, contains('Edge TTS'));
  });

  test('Edge voice and speed default to Xiaoxiao at 1.0x, persist, and fall back from bad values', () async {
    expect(edgeVoices.first, edgeVoice);
    expect(edgeRates, contains(0));
    SharedPreferences.setMockInitialValues({});
    final first = ProviderContainer();
    addTearDown(first.dispose);
    final initial = await first.read(speechVoiceSettingsProvider.notifier).ready();
    expect(initial.edgeVoice, edgeVoice);
    expect(initial.edgeRate, 0);

    await first.read(speechVoiceSettingsProvider.notifier).update(
      initial.copyWith(edgeVoice: 'zh-CN-YunxiNeural', edgeRate: 50),
    );
    final second = ProviderContainer();
    addTearDown(second.dispose);
    final saved = await second.read(speechVoiceSettingsProvider.notifier).ready();
    expect(saved.edgeVoice, 'zh-CN-YunxiNeural');
    expect(saved.edgeRate, 50);

    SharedPreferences.setMockInitialValues({
      'speech_voice_v1': '{"source":"edge","edgeVoice":"bad","edgeRate":7}',
    });
    final third = ProviderContainer();
    addTearDown(third.dispose);
    final fallback = await third.read(speechVoiceSettingsProvider.notifier).ready();
    expect(fallback.edgeVoice, edgeVoice);
    expect(fallback.edgeRate, 0);
  });
}
