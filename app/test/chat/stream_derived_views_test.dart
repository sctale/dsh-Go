// Streaming replies must not rebuild /find or the trajectory/step panels, nor
// rescan the durable history on every text delta.

import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/state/session_find.dart';
import 'package:dsh_app/ui/chat/run_info.dart';
import 'package:dsh_app/ui/chat/session_find_sheet.dart';
import 'package:dsh_app/ui/chat/step_detail_page.dart';
import 'package:dsh_app/ui/chat/trajectory_sheet.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/run_info_fixture.dart';

const _session = 's1';

ChatTranscript _historyWithDraft() {
  final t = ChatTranscript();
  void log(int seq, String type, Map<String, Object?> data) => t.apply(
    parseFollowFrame(_session, {
      'type': 'event',
      'event': {'seq': seq, 'time': 1792700000000 + seq, 'type': type, 'data': data},
    }),
  );
  log(1, 'turn/start', {'turn': 1});
  log(2, 'user/message', {
    'role': 'user',
    'content': [
      {'type': 'text', 'text': '第一个问题'},
    ],
    'source': {'kind': 'user'},
  });
  log(3, 'assistant/message', {
    'turn': 1,
    'step': 1,
    'message': {
      'role': 'assistant',
      'content': [
        {'type': 'text', 'text': '旧回答内容'},
      ],
      'source': {'kind': 'llm', 'model': 'deepseek-flash'},
    },
  });
  log(4, 'turn/end', {
    'turn': 1,
    'reason': {'kind': 'completed'},
  });
  t.apply(const AssistantStreamStarted('probe', 0, turn: 2, step: 1, startedAfterSeq: 4));
  t.apply(
    AssistantChunkEvent(
      'probe',
      0,
      index: 0,
      time: DateTime(2026, 12, 30),
      chunk: const TextDeltaChunk(0, '正在'),
    ),
  );
  return t;
}

void main() {
  setUpAll(loadTestFonts);

  test('text deltas reuse the cached searchable/tool/assistant projections', () {
    final t = _historyWithDraft();
    final first = t.items;
    final searchable = findableChatItems(first);
    final tools = toolsById(first);
    final assistant = assistantBySeq(first, 3);
    expect(findChatMatches(searchable, '旧回答').single.messageId, 'a3');
    expect(assistant?.text, '旧回答内容');
    expect(tools, isEmpty);

    for (var i = 0; i < 12; i++) {
      t.apply(
        AssistantChunkEvent(
          'probe',
          0,
          index: i + 1,
          time: DateTime(2026, 12, 30),
          chunk: TextDeltaChunk(0, '字$i'),
        ),
      );
      final next = t.items;
      expect(identical(next, first), isFalse);
      expect(identical(findableChatItems(next), searchable), isTrue);
      expect(identical(toolsById(next), tools), isTrue);
      expect(identical(assistantBySeq(next, 3), assistant), isTrue);
    }
  });

  testWidgets('an open /find sheet does not rebuild on streaming text deltas', (tester) async {
    final t = _historyWithDraft();
    final harness = ChatHarness(
      session: _session,
      states: {_session: ChatState(items: t.items, loading: false)},
    );
    usePhoneView(tester);
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showSessionFindSheet(context, _session),
              child: const Text('find'),
            ),
          ),
        ),
        overrides: harness.overrides,
      ),
    );
    await tester.tap(find.text('find'));
    await pumpFrames(tester, 10);
    await tester.enterText(find.byKey(const ValueKey('chat-find-query')), '旧回答');
    await pumpFrames(tester, 4);
    expect(find.byKey(const ValueKey('chat-find-a3')), findsOneWidget);

    var builds = 0;
    final previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      previous?.call(element, builtOnce);
      if (element.widget is TextField && element.widget.key == const ValueKey('chat-find-query')) builds++;
    };
    try {
      for (var i = 0; i < 12; i++) {
        t.apply(
          AssistantChunkEvent(
            'probe',
            0,
            index: i + 1,
            time: DateTime(2026, 12, 30),
            chunk: TextDeltaChunk(0, '字$i'),
          ),
        );
        harness.controllers[_session]!.emit(ChatState(items: t.items, loading: false));
        await tester.pump(const Duration(milliseconds: 16));
      }
    } finally {
      debugOnRebuildDirtyWidget = previous;
    }
    debugPrint('[DERIVED] /find sheet rebuilds for 12 text deltas: $builds');
    expect(builds, 0);
    expect(find.byKey(const ValueKey('chat-find-a3')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
  });

  for (final view in ['trajectory', 'step']) {
    testWidgets('$view stays still while another reply streams', (tester) async {
      final transcript = runInfoTranscript();
      transcript.apply(const AssistantStreamStarted('probe', 0, turn: 2, step: 9, startedAfterSeq: 9999));
      transcript.apply(
        AssistantChunkEvent(
          'probe',
          0,
          index: 0,
          time: runInfoT0,
          chunk: const TextDeltaChunk(0, '正在'),
        ),
      );
      ChatState state() => ChatState(
        items: transcript.items,
        turns: transcript.turns,
        running: true,
        loading: false,
      );
      final harness = ChatHarness(session: _session, states: {_session: state()});
      usePhoneView(tester);
      await tester.pumpWidget(
        testApp(
          view == 'trajectory'
              ? const Scaffold(body: TrajectorySheet(sessionId: _session, turn: 1))
              : const StepDetailPage(sessionId: _session, turn: 1, kind: TraceKind.model, step: 1),
          overrides: harness.overrides,
        ),
      );
      await pumpFrames(tester, 8);

      var builds = 0;
      final previous = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        previous?.call(element, builtOnce);
        if (view == 'trajectory' && element.widget is TrajectorySheet) builds++;
        if (view == 'step' && element.widget is StepDetailPage) builds++;
      };
      try {
        for (var i = 0; i < 12; i++) {
          transcript.apply(
            AssistantChunkEvent(
              'probe',
              0,
              index: i + 1,
              time: runInfoT0,
              chunk: TextDeltaChunk(0, '字$i'),
            ),
          );
          harness.controllers[_session]!.emit(state());
          await tester.pump(const Duration(milliseconds: 16));
        }
      } finally {
        debugOnRebuildDirtyWidget = previous;
      }
      debugPrint('[DERIVED] $view rebuilds for 12 text deltas: $builds');
      expect(builds, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
    });
  }
}
