// A keyboard's inset changes on every frame of its open/close animation.
// The chat page must not rebuild for those frames: the "typing" boolean is read
// through [ChatTypingScope] (rebuilds only when it flips), the composer's live
// inset arrives through a ValueListenable, and only the Scaffold/list reflow
// because the body actually resizes with the keyboard.

import 'package:dsh_app/state/chat_state.dart';
import 'package:dsh_app/ui/chat/chat_chrome.dart';
import 'package:dsh_app/ui/chat/chat_header.dart';
import 'package:dsh_app/ui/chat/chat_list.dart';
import 'package:dsh_app/ui/chat/chat_screen.dart';
import 'package:dsh_app/ui/chat/composer.dart';
import 'package:dsh_app/ui/pets/pet_stage.dart';
import 'package:dsh_app/ui/shell/adaptive/adaptive_layout.dart' show WindowClass;
import 'package:dsh_app/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/sample_chat.dart';

ChatState _conversation() => ChatState(
  title: '键盘重建测量',
  loading: false,
  running: false,
  model: testCatalog.defaultSelection,
  items: [
    for (var i = 0; i < 10; i++) ...[
      user(i * 2 + 1, '第 ${i + 1} 轮问题：看看这段代码为什么会卡顿。'),
      assistant(i * 2 + 2, '收到，第 ${i + 1} 轮回答：\n\n```dart\nvoid main() {}\n```\n\n- 一\n- 二\n\n一段正文。'),
    ],
  ],
);

/// Mirrors the app root: the boolean lives in an inherited scope, computed from
/// the page-level MediaQuery, so only dependents on that boolean rebuild.
class _TypingHost extends StatelessWidget {
  const _TypingHost({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final typing = media.viewInsets.bottom > 0 && media.size.height < WindowClass.compactHeight;
    return ChatTypingScope(typing: typing, child: child);
  }
}

void main() {
  testWidgets('keyboard inset frames do not rebuild the chat page', (tester) async {
    usePhoneView(tester);
    final harness = ChatHarness(session: 's1', states: {'s1': _conversation()});
    await tester.pumpWidget(
      testApp(
        const _TypingHost(child: AppMotionScope(fluid: false, child: ChatScreen())),
        overrides: harness.overrides,
      ),
    );
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(Composer), findsOneWidget);
    // One keyboard open/close first: one-time settle work (theme, header state)
    // must not be charged to the rebuild measurement below.
    tester.view.viewInsets = FakeViewPadding(bottom: 50.0 * tester.view.devicePixelRatio);
    await tester.pump(const Duration(milliseconds: 16));
    tester.view.viewInsets = const FakeViewPadding();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 200));

    final counts = <Type, int>{};
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      final type = element.widget.runtimeType;
      if (_watched.contains(type)) counts[type] = (counts[type] ?? 0) + 1;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    // A settle frame after hooking, before the keyboard starts moving.
    await tester.pump(const Duration(milliseconds: 16));
    counts.clear();

    for (var i = 1; i <= 6; i++) {
      tester.view.viewInsets = FakeViewPadding(bottom: 50.0 * i * tester.view.devicePixelRatio);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 16));

    for (final type in _watched) {
      // The header may take one rebuild as the Scaffold's body resizes; the
      // page, chrome, list, composer and pet must not rebuild per frame.
      final allowed = type == ChatHeader ? 1 : 0;
      expect(counts[type] ?? 0, lessThanOrEqualTo(allowed), reason: '$type rebuilt for a keyboard inset frame');
    }
    expect(find.byType(Composer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

const _watched = <Type>{
  ChatScreen,
  ChatChrome,
  ChatList,
  ChatHeader,
  Composer,
  PetStage,
  PetLayer,
};
