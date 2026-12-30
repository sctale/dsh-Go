// 在当前对话已加载的消息里查找：只收提问与每轮最终回答——它们总在列表里
// 独立成行，点结果能跳到那条消息；折叠进过程里的文字不参与，免得点了没反应。

import 'package:dsh_client/dsh_client.dart';

import 'session_search.dart';

/// One match from [findChatMatches]: the message to jump to and its excerpt.
class ChatFindMatch {
  const ChatFindMatch({
    required this.messageId,
    required this.fromUser,
    required this.text,
    required this.ranges,
  });

  final String messageId;
  final bool fromUser;
  final String text;
  final List<MatchRange> ranges;
}

final _findableCache = Expando<List<ChatItem>>('findable chat items');
final _findableDurableCache = Expando<List<ChatItem>>('findable durable items');

bool _findable(ChatItem item) => switch (item) {
  AssistantChatItem(:final streaming, :final screenLine, :final interrupted, :final text) =>
    !streaming && !screenLine && !interrupted && text.trim().isNotEmpty,
  _ => true,
};

List<ChatItem> _filterFindable(List<ChatItem> items) => [
  for (final item in items)
    if (_findable(item)) item,
];

/// The chat items [findChatMatches] can use. A streaming reply's text deltas
/// leave this projection identical (same list instance), so an open /find
/// sheet does not rescan the conversation on every chunk; completed history is
/// cached per immutable list and only the small draft tail is checked.
List<ChatItem> findableChatItems(List<ChatItem> items) {
  if (items is LiveChatItems) {
    final durable = items.durableItems;
    final base = _findableDurableCache[durable] ??= _filterFindable(durable);
    List<ChatItem>? tail;
    for (var i = items.durableLength; i < items.length; i++) {
      final item = items[i];
      if (_findable(item)) (tail ??= [...base]).add(item);
    }
    return tail ?? base;
  }
  return _findableCache[items] ??= _filterFindable(items);
}

/// Prompts and each turn's final answer in [items] matching every term of
/// [query], newest first. Empty when the query has no terms.
List<ChatFindMatch> findChatMatches(List<ChatItem> items, String query) {
  final terms = searchTerms(query);
  if (terms.isEmpty) return const [];

  final messages = <({String messageId, bool fromUser, String text})>[];
  ({String messageId, bool fromUser, String text})? answer;
  void flush() {
    final pending = answer;
    if (pending == null) return;
    messages.add(pending);
    answer = null;
  }

  for (final item in items) {
    if (item is UserChatItem) {
      flush();
      if (item.text.trim().isNotEmpty) {
        messages.add((messageId: 'u${item.seq}', fromUser: true, text: item.text));
      }
    } else if (item is ToolChatItem) {
      // Assistant text followed by a tool call is process, not the turn's
      // final answer; the answer comes after the tools.
      answer = null;
    } else if (item is AssistantChatItem) {
      if (item.screenLine || item.streaming || item.interrupted || item.text.trim().isEmpty) continue;
      answer = (messageId: item.id, fromUser: false, text: item.text);
    }
  }
  flush();

  final matches = <ChatFindMatch>[];
  for (final message in messages) {
    final folded = foldForSearch(message.text);
    if (!terms.every(folded.contains)) continue;
    final ranges = matchRanges(message.text, terms);
    if (ranges.isEmpty) continue;
    final excerpt = excerptAround(message.text, ranges);
    matches.add(
      ChatFindMatch(
        messageId: message.messageId,
        fromUser: message.fromUser,
        text: excerpt.text,
        ranges: excerpt.ranges,
      ),
    );
  }
  return matches.reversed.toList(growable: false);
}
