// 对话内查找：/find 在当前对话已加载的提问与最终回答里找关键词，点结果跳到
// 那条消息；纯函数只收提问与每轮最终回答（被折叠的过程不参与）。

import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/state/session_find.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/composer.dart';
import 'package:dsh_app/ui/chat/slash_palette.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

final _today = DateTime(2026, 12, 27, 9);

UserChatItem _prompt(int turn) =>
    UserChatItem(seq: turn * 2 + 1, time: _today, text: 'Prompt $turn', images: const [], files: const []);

AssistantChatItem _reply(int turn) => AssistantChatItem(
  id: 'a${turn * 2 + 2}',
  seq: turn * 2 + 2,
  time: _today,
  text: 'Answer $turn\n\n${'A long paragraph that takes a few lines to read. ' * 6}',
  reasoning: '',
  model: 'deepseek-v4-pro',
);

List<ChatItem> _turns(int from, int to) => [
  for (var turn = from; turn < to; turn++) ...[_prompt(turn), _reply(turn)],
];

final _field = find.descendant(of: find.byType(Composer), matching: find.byType(TextField));

Finder _row(String name) => find
    .ancestor(
      of: find.descendant(of: find.byType(SlashPalette), matching: find.textContaining('/$name')),
      matching: find.byType(InkWell),
    )
    .first;

Future<void> _mount(WidgetTester tester, ChatState state) async {
  usePhoneView(tester);
  mockClipboard(tester);
  final harness = ChatHarness(session: 's1', states: {'s1': state});
  await tester.pumpWidget(testApp(const ChatScreen(), overrides: harness.overrides));
  await pumpFrames(tester, 8);
}

void main() {
  setUpAll(loadTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('findChatMatches', () {
    test('keeps prompts and final answers only, newest first, case and width folded', () {
      final items = <ChatItem>[
        UserChatItem(seq: 1, time: _today, text: '帮我写一个 spec', images: const [], files: const []),
        AssistantChatItem(id: 'a2', seq: 2, text: '我先看看文件', reasoning: ''),
        ToolChatItem(callId: 'c1', name: 'read_file', arguments: '{}', status: ToolStatus.succeeded, seq: 3),
        AssistantChatItem(id: 'a4', seq: 4, text: '完成了 ＳＰＥＣ 文档', reasoning: ''),
        UserChatItem(seq: 5, time: _today, text: '再检查 spec', images: const [], files: const []),
        AssistantChatItem(id: 'a6', seq: 6, text: '检查通过', reasoning: ''),
      ];
      final matches = findChatMatches(items, 'spec');
      expect(matches.map((m) => m.messageId).toList(), ['u5', 'a4', 'u1']);
      expect(matches.map((m) => m.fromUser).toList(), [true, false, true]);
      expect(matches.firstWhere((m) => m.messageId == 'a4').text, contains('ＳＰＥＣ'));
      expect(findChatMatches(items, ''), isEmpty);
      expect(findChatMatches(items, 'spec 文档').map((m) => m.messageId).toList(), ['a4']);
      expect(findChatMatches(items, '不存在'), isEmpty);
    });
  });

  testWidgets('finds a message in this chat and jumps to it', (tester) async {
    await _mount(tester, ChatState(items: _turns(0, 30), loading: false));
    await tester.enterText(_field, '/find');
    await pumpFrames(tester, 3);
    await tester.tap(_row('find'));
    await pumpFrames(tester, 10);
    expect(find.byKey(const ValueKey('chat-find-query')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('chat-find-query')), 'Prompt 12');
    await pumpFrames(tester, 3);
    final hit = find.byKey(const ValueKey('chat-find-u25'));
    expect(hit, findsOneWidget);
    await tester.tap(hit);
    await pumpFrames(tester, 12);
    expect(find.byKey(const ValueKey('chat-find-query')), findsNothing);
    expect(find.text('Prompt 12').hitTestable(), findsOneWidget);
  });

  testWidgets('/find with keywords opens with results already', (tester) async {
    await _mount(tester, ChatState(items: _turns(0, 30), loading: false));
    await tester.enterText(_field, '/find Answer 3');
    await pumpFrames(tester, 3);
    await tester.tap(find.byIcon(AppIcons.send));
    await pumpFrames(tester, 10);
    final hit = find.byKey(const ValueKey('chat-find-a8'));
    expect(hit, findsOneWidget);
    await tester.tap(hit);
    await pumpFrames(tester, 12);
    expect(find.text('Answer 3').hitTestable(), findsOneWidget);
  });
}
