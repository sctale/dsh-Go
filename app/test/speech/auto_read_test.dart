// 自动朗读新回复：一轮结束时只读最后一条完整助手回复；开关默认关，失败轮次、
// 后台和正在读同一条时不重复触发。

import 'package:dsh_app/companion/companion_voice_source.dart';
import 'package:dsh_app/speech/read_aloud.dart';
import 'package:dsh_app/speech/speech_settings.dart';
import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/state/voice_state.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart';

class _AutoReadVoice extends SpeechVoiceSettingsController {
  _AutoReadVoice(this.enabled);
  final bool enabled;

  @override
  CompanionVoiceSettings get defaults => CompanionVoiceSettings(source: CompanionVoiceSource.edge, on: enabled);

  @override
  CompanionVoiceSettings? build() => defaults;

  @override
  Future<CompanionVoiceSettings> ready() async => defaults;
}

class _Speech extends ReadAloudController {
  final toggled = <(String, String)>[];

  @override
  ReadAloudState build() => const ReadAloudState();

  @override
  Future<void> toggle(String messageId, String markdown, {void Function(Object error)? onError}) async {
    toggled.add((messageId, markdown));
    state = ReadAloudState(id: messageId, phase: ReadAloudPhase.playing);
  }

  void playing(String id) => state = ReadAloudState(id: id, phase: ReadAloudPhase.playing);
}

final _time = DateTime(2026, 12, 27, 9);

UserChatItem _prompt(int seq) => UserChatItem(seq: seq, time: _time, text: '问题 $seq', images: const [], files: const []);

AssistantChatItem _reply(int seq, String text) => AssistantChatItem(
  id: 'a$seq',
  seq: seq,
  time: _time,
  text: text,
  reasoning: '',
  model: 'deepseek-v4-pro',
);

ChatState _state(List<ChatItem> items, {bool running = false}) =>
    ChatState(items: items, running: running, loading: false);

Future<(_Speech, FakeChatController)> _mount(WidgetTester tester, {required bool autoRead}) async {
  SharedPreferences.setMockInitialValues(autoRead ? {'speech_voice_enabled': true} : {});
  usePhoneView(tester);
  mockClipboard(tester);
  final harness = ChatHarness(
    session: 's1',
    states: {
      's1': _state([_prompt(1), _reply(2, '历史回答')]),
    },
  );
  await tester.pumpWidget(
    testApp(
      const ChatScreen(),
      overrides: [
        ...harness.overrides,
        speechVoiceSettingsProvider.overrideWith(() => _AutoReadVoice(autoRead)),
        readAloudProvider.overrideWith(_Speech.new),
      ],
    ),
  );
  await pumpFrames(tester, 6);
  final container = ProviderScope.containerOf(tester.element(find.byType(ChatScreen)));
  return (container.read(readAloudProvider.notifier) as _Speech, harness.controllers['s1']!);
}

Future<void> _finishTurn(WidgetTester tester, FakeChatController chat, {required ChatState last}) async {
  chat.emit(_state([_prompt(1), _reply(2, '历史回答'), _prompt(3)], running: true));
  await pumpFrames(tester, 2);
  chat.emit(last);
  await pumpFrames(tester, 12);
}

void main() {
  setUpAll(loadTestFonts);
  tearDown(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('reads the final reply aloud once a turn finishes', (tester) async {
    final (speech, chat) = await _mount(tester, autoRead: true);
    await _finishTurn(
      tester,
      chat,
      last: _state([_prompt(1), _reply(2, '历史回答'), _prompt(3), _reply(4, '新回复内容')]),
    );
    expect(speech.toggled.map((e) => e.$1).toList(), ['a4']);
    expect(speech.toggled.single.$2, '新回复内容');
  });

  testWidgets('does nothing while the switch is off', (tester) async {
    final (speech, chat) = await _mount(tester, autoRead: false);
    await _finishTurn(
      tester,
      chat,
      last: _state([_prompt(1), _reply(2, '历史回答'), _prompt(3), _reply(4, '新回复内容')]),
    );
    expect(speech.toggled, isEmpty);
  });

  testWidgets('skips a failed turn and a reply already being read', (tester) async {
    final (speech, chat) = await _mount(tester, autoRead: true);
    await _finishTurn(
      tester,
      chat,
      last: _state([
        _prompt(1),
        _reply(2, '历史回答'),
        _prompt(3),
        _reply(4, '写到一半'),
        NoticeChatItem(seq: 5, kind: 'error', text: '出错了'),
      ]),
    );
    expect(speech.toggled, isEmpty);

    speech.playing('a8');
    await _finishTurn(
      tester,
      chat,
      last: _state([_prompt(1), _reply(2, '历史回答'), _prompt(7), _reply(8, '同一条回复')]),
    );
    expect(speech.toggled, isEmpty);
  });

  testWidgets('does not read while dictation is active', (tester) async {
    final (speech, chat) = await _mount(tester, autoRead: true);
    final container = ProviderScope.containerOf(tester.element(find.byType(ChatScreen)));
    container.read(voiceInputActiveProvider.notifier).set(true);
    await _finishTurn(
      tester,
      chat,
      last: _state([_prompt(1), _reply(2, '历史回答'), _prompt(3), _reply(4, '听写中的回复')]),
    );
    expect(speech.toggled, isEmpty);
  });

  testWidgets('does not read while the app is in the background', (tester) async {
    final (speech, chat) = await _mount(tester, autoRead: true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    try {
      await _finishTurn(
        tester,
        chat,
        last: _state([_prompt(1), _reply(2, '历史回答'), _prompt(3), _reply(4, '后台时的回复')]),
      );
      expect(speech.toggled, isEmpty);
    } finally {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
  });
}
