// 对话内查找：/find 打开的弹层，在已加载的提问与最终回答里按关键词查找，
// 点结果返回匹配项，由 ChatScreen 用 chatReveal 跳到那条消息。

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../state/chat_state.dart';
import '../../state/session_find.dart';
import '../common/app_sheet.dart';
import '../common/sheet_title_bar.dart';
import '../shell/session_search_page.dart' show HighlightedText;
import '../theme/app_icons.dart';

Future<ChatFindMatch?> showSessionFindSheet(
  BuildContext context,
  String sessionId, {
  String initialQuery = '',
}) => showAppSheet<ChatFindMatch>(
  context,
  isScrollControlled: true,
  builder: (_) => _SessionFindSheet(sessionId: sessionId, initialQuery: initialQuery),
);

class _SessionFindSheet extends ConsumerStatefulWidget {
  const _SessionFindSheet({required this.sessionId, required this.initialQuery});

  final String sessionId;
  final String initialQuery;

  @override
  ConsumerState<_SessionFindSheet> createState() => _SessionFindSheetState();
}

class _SessionFindSheetState extends ConsumerState<_SessionFindSheet> {
  late final _query = TextEditingController(text: widget.initialQuery);
  final _focus = FocusNode();

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = ref.watch(chatProvider(widget.sessionId).select((s) => findableChatItems(s.items)));
    final query = _query.text.trim();
    final matches = findChatMatches(items, query);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetTitleBar(l10n.chatFindTitle),
              Padding(
                padding: const EdgeInsets.fromLTRB(SheetTitleBar.inset, 4, SheetTitleBar.inset, 10),
                child: TextField(
                  key: const ValueKey('chat-find-query'),
                  controller: _query,
                  focusNode: _focus,
                  autofocus: true,
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: l10n.chatFindHint,
                    prefixIcon: const Icon(AppIcons.search, size: 20),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: l10n.commonClear,
                            icon: const Icon(AppIcons.close, size: 18),
                            onPressed: () {
                              _query.clear();
                              setState(() {});
                              _focus.requestFocus();
                            },
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Expanded(
                child: query.isEmpty
                    ? const SizedBox.shrink()
                    : matches.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            l10n.chatFindEmpty,
                            key: const ValueKey('chat-find-empty'),
                            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      )
                    : ListView.builder(
                        key: const ValueKey('chat-find-results'),
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: matches.length,
                        itemBuilder: (context, i) {
                          final match = matches[i];
                          return _ResultRow(
                            key: ValueKey('chat-find-${match.messageId}'),
                            match: match,
                            label: match.fromUser ? l10n.chatFindMe : 'AI',
                            onTap: () => Navigator.of(context).pop(match),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({super.key, required this.match, required this.label, required this.onTap});

  final ChatFindMatch match;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = theme.textTheme.bodyMedium!.copyWith(fontSize: 15, height: 1.45, color: scheme.onSurface);
    final mark = base.copyWith(fontWeight: FontWeight.w600, color: scheme.primary);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(SheetTitleBar.inset, 10, SheetTitleBar.inset, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              padding: const EdgeInsets.symmetric(vertical: 2),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(label, style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: HighlightedText(
                match.text,
                ranges: match.ranges,
                style: base,
                highlight: mark,
                maxLines: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
