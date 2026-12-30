// Voice-input options: 语音识别润色 defaults on, hotwords split on new lines
// and commas, and both persist across provider containers.

import 'package:dsh_app/state/voice_input_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('parses hotwords on lines or commas, trimmed, deduplicated, in order', () {
    expect(parseVoiceHotwords(' DSH Go \n TapArena，dsh go\n\nTapArena、星岛小队 '), [
      'DSH Go',
      'TapArena',
      '星岛小队',
    ]);
    expect(parseVoiceHotwords('dsh go\nDSH Go'), ['dsh go']);
    expect(parseVoiceHotwords(''), isEmpty);
    expect(parseVoiceHotwords(' , \n '), isEmpty);
  });

  test('polish defaults on and both options persist', () async {
    SharedPreferences.setMockInitialValues({});
    final first = ProviderContainer();
    addTearDown(first.dispose);
    final initial = await first.read(voiceInputSettingsProvider.notifier).ready();
    expect(initial.polish, isTrue);
    expect(initial.hotwords, isEmpty);

    await first.read(voiceInputSettingsProvider.notifier).setPolish(false);
    await first.read(voiceInputSettingsProvider.notifier).setHotwords('DSH Go\nTapArena，DSH Go');

    final second = ProviderContainer();
    addTearDown(second.dispose);
    final saved = await second.read(voiceInputSettingsProvider.notifier).ready();
    expect(saved.polish, isFalse);
    expect(saved.hotwords, ['DSH Go', 'TapArena']);
  });
}
