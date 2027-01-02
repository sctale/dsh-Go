// Built-in TinyASR dictation: automatic mode prefers it offline, explicit mode
// streams partials, stop delivers the final transcript, limit stops it, cancel
// drops everything, and unavailable devices say so.
import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/voice_settings.dart';
import 'package:dsh_app/ui/chat/voice/voice_bridge.dart';
import 'package:dsh_app/ui/chat/voice/voice_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/composer_fakes.dart';
import 'support/harness.dart' show loadTestFonts;

void main() {
  setUpAll(loadTestFonts);

  testWidgets('automatic mode prefers built-in TinyASR and delivers its final text', (tester) async {
    final bridge = FakeVoiceBridge(caps: const VoiceCapabilities(recognizer: true, recorder: true, tinyasr: true));
    final input = TextEditingController(text: '前缀 ');
    final voice = VoiceInputController(
      input: input,
      bridge: bridge,
      client: () => null,
      mode: () async => VoiceMode.auto,
      observeLifecycle: false,
    );
    addTearDown(voice.dispose);
    addTearDown(input.dispose);

    await voice.start();
    await tester.pump();
    expect(voice.engine, VoiceEngine.tinyasr);
    expect(voice.phase, VoicePhase.listening);
    expect(bridge.calls, contains('tinyasr:zh-Hans:120'));

    bridge.emit(const VoicePartial('你好'));
    await tester.pump();
    expect(input.text, '前缀 你好');

    bridge.tinyResult = '你好世界';
    await voice.stop();
    await tester.pump();
    expect(bridge.calls, contains('stop-tinyasr'));
    expect(input.text, '前缀 你好世界');
    expect(voice.engine, isNull);
    expect(voice.phase, VoicePhase.idle);
  });

  testWidgets('explicit System mode keeps the system recognizer', (tester) async {
    final bridge = FakeVoiceBridge(caps: const VoiceCapabilities(recognizer: true, recorder: true, tinyasr: true));
    final input = TextEditingController();
    final voice = VoiceInputController(
      input: input,
      bridge: bridge,
      client: () => null,
      mode: () async => VoiceMode.system,
      observeLifecycle: false,
    );
    addTearDown(voice.dispose);
    addTearDown(input.dispose);

    await voice.start();
    await tester.pump();
    expect(voice.engine, VoiceEngine.system);
    expect(bridge.calls, contains('recognizer'));
    expect(bridge.calls.where((c) => c.startsWith('tinyasr:')), isEmpty);
    await voice.cancel();
    await tester.pump();
  });

  testWidgets('explicit TinyASR on a device without it explains and stays idle', (tester) async {
    final bridge = FakeVoiceBridge(caps: const VoiceCapabilities(recognizer: true, recorder: true));
    final input = TextEditingController();
    final messages = <VoiceMessage>[];
    final voice = VoiceInputController(
      input: input,
      bridge: bridge,
      client: () => null,
      mode: () async => VoiceMode.tinyasr,
      observeLifecycle: false,
    )..onMessage = messages.add;
    addTearDown(voice.dispose);
    addTearDown(input.dispose);

    await voice.start();
    await tester.pump();
    expect(voice.phase, VoicePhase.idle);
    expect(messages.single.text, appL10n.voiceTinyAsrUnavailable);
    expect(bridge.calls.where((c) => c.startsWith('tinyasr:')), isEmpty);
  });

  testWidgets('the length limit stops TinyASR and delivers the transcript', (tester) async {
    final bridge = FakeVoiceBridge(caps: const VoiceCapabilities(recognizer: false, recorder: true, tinyasr: true))
      ..tinyResult = '说完了';
    final input = TextEditingController();
    final voice = VoiceInputController(
      input: input,
      bridge: bridge,
      client: () => null,
      mode: () async => VoiceMode.tinyasr,
      observeLifecycle: false,
    );
    addTearDown(voice.dispose);
    addTearDown(input.dispose);

    await voice.start();
    await tester.pump();
    bridge.emit(const VoicePartial('说'));
    await tester.pump();
    bridge.emit(const VoiceLimit());
    await tester.pump();
    expect(bridge.calls, contains('stop-tinyasr'));
    expect(input.text, '说完了');
    expect(voice.phase, VoicePhase.idle);
  });

  testWidgets('cancel drops partial text and restores the draft', (tester) async {
    final bridge = FakeVoiceBridge(caps: const VoiceCapabilities(recognizer: false, recorder: true, tinyasr: true));
    final input = TextEditingController(text: '原稿');
    final voice = VoiceInputController(
      input: input,
      bridge: bridge,
      client: () => null,
      mode: () async => VoiceMode.tinyasr,
      observeLifecycle: false,
    );
    addTearDown(voice.dispose);
    addTearDown(input.dispose);

    await voice.start();
    await tester.pump();
    bridge.emit(const VoicePartial('临时'));
    await tester.pump();
    expect(input.text, '原稿临时');
    await voice.cancel();
    await tester.pump();
    expect(input.text, '原稿');
    expect(bridge.calls, contains('cancel'));
    expect(voice.phase, VoicePhase.idle);
  });

  test('capabilities expose TinyASR from the platform channel', () async {
    const methods = MethodChannel('dsh/voice');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      methods,
      (call) async => {
        'recognizer': false,
        'recorder': true,
        'tinyasr': true,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(methods, null));
    final caps = await MethodChannelVoiceBridge().capabilities();
    expect(caps.tinyasr, isTrue);
  });
}
