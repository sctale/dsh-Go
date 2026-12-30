// A prompt waiting in the inbox from another client or an earlier run appears
// in place, but must not pull someone reading older messages back to the bottom;
// a prompt sent here still does.

import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/ui/chat/chat_list.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

final _time = DateTime(2026, 12, 30, 9);

List<ChatItem> _history() => [
  for (var i = 0; i < 60; i++)
    UserChatItem(
      seq: i,
      time: _time,
      text: '消息 $i\n第二行内容',
      images: const [],
      files: const [],
    ),
];

void main() {
  setUpAll(loadTestFonts);

  test('derived prompts from the inbox are not owned by this client', () {
    expect(PendingPrompt(requestId: 'r', text: 't', time: _time).own, isTrue);
    final external = PendingPrompt(requestId: 'r', text: 't', time: _time, own: false);
    expect(external.withMode(SendMode.steer).own, isFalse);
    expect(external.placed('i1', InboxSlot.nextTurn).own, isFalse);
    expect(external.failedAt(1).own, isFalse);
    expect(external == PendingPrompt(requestId: 'r', text: 't', time: _time), isFalse);
  });

  testWidgets('external inbox prompts do not pull a scrolled-up reader down', (tester) async {
    final items = _history();
    final harness = ChatHarness(session: 's1', states: {'s1': ChatState(items: items, loading: false)});
    usePhoneView(tester);
    await tester.pumpWidget(
      testApp(
        const Scaffold(body: ChatList(sessionId: 's1', topInset: 24, bottomInset: 6)),
        overrides: harness.overrides,
      ),
    );
    await pumpFrames(tester);
    final position = tester.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!.position;
    expect(position.maxScrollExtent - position.minScrollExtent, greaterThan(400));
    // Center-anchored history grows into negative offsets above the bottom.
    position.jumpTo(position.maxScrollExtent - 220);
    await tester.pump(const Duration(milliseconds: 16));
    await pumpFrames(tester, 4);
    final before = position.pixels;

    harness.controllers['s1']!.emit(
      ChatState(
        items: items,
        loading: false,
        pending: [
          PendingPrompt(requestId: 'elsewhere', text: '别的端发来的', time: _time, inboxId: 'inbox-1', own: false),
        ],
      ),
    );
    await pumpFrames(tester, 20);
    expect(position.pixels, closeTo(before, 2), reason: 'an external pending prompt keeps the reader in place');

    harness.controllers['s1']!.emit(
      ChatState(
        items: items,
        loading: false,
        pending: [PendingPrompt(requestId: 'mine', text: '我刚发的', time: _time)],
      ),
    );
    await pumpFrames(tester, 30);
    expect(position.pixels, closeTo(position.maxScrollExtent, 2), reason: 'our own sent prompt returns to the bottom');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
  });
}
