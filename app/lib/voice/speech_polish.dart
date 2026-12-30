// Voice-input text clean-up: a small deterministic tidy applied first, and an
// optional short model request that turns dictated wording into clean written
// text (the Qoder-style 语音识别润色). Only the transcript text is sent, never
// audio; failures keep the tidy text.

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Dictation polish for the composer: [prepare] runs synchronously before the
/// words go into the draft; [refine] may replace them in place afterwards.
class VoicePolisher {
  const VoicePolisher({required this.prepare, this.refine});

  final String Function(String raw) prepare;
  final Future<String?> Function(String text)? refine;
}

/// Removes standalone filler sounds and hesitation phrases, collapses a
/// repeated lead-in and doubled punctuation/spaces, and normalises Latin
/// hotwords. Meaningful words and code are left for the model step.
String tidySpeech(String raw, {List<String> hotwords = const []}) {
  var text = raw.trim();
  if (text.isEmpty) return text;
  // Filler sounds at the start (with adjacent punctuation/space).
  const filler = r'(?:嗯+|呃+|额+|唔+|啊+|哎+|哎哟|嗯哼)';
  final leadFiller = RegExp('^\\s*$filler(?=\$|[\\s，,、。！？!?；;：:])\\s*(?:[，,、。！？!?；;：:]\\s*)?');
  while (leadFiller.hasMatch(text)) {
    text = text.replaceFirst(leadFiller, '');
  }
  // Filler sounds between/after punctuation: keep the stronger punctuation
  // (a comma + filler + full stop becomes a full stop, not "，。").
  text = text.replaceAllMapped(
    RegExp('([，,。！？!?；;：:、])\\s*$filler(?=\\s*[，,。！？!?；;：:、]|\\s|\$)\\s*([，,。！？!?；;：:、])?'),
    (m) {
      final lead = m[1]!;
      final trail = m[2];
      if (trail == null) return m.end == text.length ? '' : lead;
      const strong = '。！？!?';
      if (strong.contains(trail)) return trail;
      if (strong.contains(lead)) return lead;
      return lead;
    },
  );
  // Filler sounds standing alone before a newline/end (e.g. "好的 嗯").
  text = text.replaceAllMapped(RegExp('\\s+$filler(?=\\s*\$)', multiLine: false), (_) => '');
  // Leading hesitation phrases ("那个，" / "就是说，" …) after a sentence boundary.
  text = text.replaceAllMapped(
    RegExp(r'(^|[。！？!?\n])\s*(?:那个|这个|就是说|然后呢|怎么说呢|反正就是|你懂的)\s*[，,]\s*'),
    (m) => m[1]!,
  );
  // English fillers at a sentence start: "Um, ..." / "uh ...".
  text = text.replaceAllMapped(
    RegExp(r'(^|[.!?]\s+)(?:um+|uh+|erm+|hmm+)\s*[,，]?\s+', caseSensitive: false),
    (m) => m[1]!,
  );
  // A lead-in said twice with a comma between: "我想问一下，我想问一下……".
  text = text.replaceAllMapped(
    RegExp(r'([^，,。！？!?；;：:\n]{2,24})[，,]\s*\1'),
    (m) => m[1]!,
  );
  // Spaces and punctuation.
  text = text.replaceAll(RegExp(r'[ \t]+'), ' ');
  text = text.replaceAllMapped(RegExp(r'[ \t]+([，。！？；：、）」』】])'), (m) => m[1]!);
  text = text.replaceAllMapped(RegExp(r'([（「『【])[ \t]+'), (m) => m[1]!);
  text = text.replaceAllMapped(RegExp(r'([，。！？；：、])[ \t]+'), (m) => m[1]!);
  text = text.replaceAllMapped(RegExp(r'([，。！？；：、])\1+'), (m) => m[1]!);
  // Only filler and punctuation left: nothing worth keeping.
  if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(text)) return '';
  return applyHotwords(text, hotwords).trim();
}

final _latin = RegExp(r'[A-Za-z]');

/// Rewrites Latin-script hotwords in their exact spelling (ignoring case and
/// spaces, e.g. "dsh go" → "DSH Go"). Chinese hotwords are left for the model.
String applyHotwords(String text, List<String> hotwords) {
  var out = text;
  final seen = <String>{};
  for (final raw in hotwords) {
    final word = raw.trim();
    if (word.isEmpty || !_latin.hasMatch(word)) continue;
    // The first spelling wins: "DSH Go" then "dsh go" must not undo it.
    final key = word.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (!seen.add(key)) continue;
    final tokens = word.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s*');
    final pattern = RegExp('(?<![A-Za-z0-9_])$tokens(?![A-Za-z0-9_])', caseSensitive: false);
    out = out.replaceAllMapped(pattern, (_) => word);
  }
  return out;
}

/// Where one polish request goes: a model route the app may call directly.
class VoicePolishTarget {
  const VoicePolishTarget({
    required this.endpoint,
    required this.model,
    this.apiKey = '',
    this.headers = const {},
    this.disableThinking = false,
  });

  final Uri endpoint;
  final String model;
  final String apiKey;
  final Map<String, String> headers;
  final bool disableThinking;
}

String buildVoicePolishSystemPrompt(List<String> hotwords) {
  final words = [for (final w in hotwords) w.trim()].where((w) => w.isNotEmpty).toList();
  return [
    '请把下面的语音转写整理成通顺的书面文字，只做必要的润色：',
    '去掉口头禅、语气词、停顿和重复，修正明显的口误、标点和大小写；',
    '保留原意、原有的语言（中英混说照旧）以及所有代码、数字、路径和技术名词；',
    '不要回答问题，不要扩写或补充原文没有的内容，不要解释，不要加引号、前缀或 Markdown，只输出整理后的文字。',
    if (words.isNotEmpty) '专有名词按以下常用词纠正：${words.join('、')}。',
  ].join('\n');
}

Map<String, Object?> buildVoicePolishBody(VoicePolishTarget target, String text, {List<String> hotwords = const []}) => {
  'model': target.model,
  'messages': [
    {'role': 'system', 'content': buildVoicePolishSystemPrompt(hotwords)},
    {'role': 'user', 'content': text},
  ],
  'stream': false,
  if (target.disableThinking) 'thinking': {'type': 'disabled'},
};

/// Cleans a model's polish response: trims, drops one wrapping code fence or
/// paired quotes, and caps runaway output. Null when unusable.
String? cleanPolishedText(String raw, {required int sourceLength}) {
  var s = raw.trim();
  final fence = RegExp(r'^```[A-Za-z0-9_+-]*\n([\s\S]*?)\n```$').firstMatch(s);
  if (fence != null) s = fence.group(1)!.trim();
  if (s.length >= 2) {
    const closing = {'"': '"', '“': '”', "'": "'", '‘': '’'};
    if (closing[s[0]] == s[s.length - 1]) s = s.substring(1, s.length - 1).trim();
  }
  s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  if (s.isEmpty || s.length > sourceLength * 3 + 80) return null;
  return s;
}

/// Very short replies ("好的", "嗯") are not worth a model round trip.
const polishMinChars = 6;

/// Upper bound on a polish answer body; anything larger is refused before
/// decoding so a misbehaving endpoint cannot grow memory without bound.
const polishMaxResponseBytes = 64 * 1024;

/// Only HTTPS endpoints, or HTTP on loopback (a local test server). Plain HTTP
/// to any other host would leak the transcript and API key in clear text.
bool polishEndpointAllowed(Uri uri) {
  if (uri.scheme == 'https') return uri.host.isNotEmpty;
  if (uri.scheme != 'http') return false;
  return const {'localhost', '127.0.0.1', '::1'}.contains(uri.host.toLowerCase());
}

/// One short polish request. Returns the cleaned text, or null when the
/// text is too short, the request failed, was refused, or the answer was
/// unusable.
Future<String?> refineSpeechWithClient(
  http.Client client,
  VoicePolishTarget target,
  String text, {
  List<String> hotwords = const [],
  Duration timeout = const Duration(seconds: 9),
}) async {
  if (text.trim().runes.length < polishMinChars) return null;
  if (!polishEndpointAllowed(target.endpoint)) return null;
  final request = http.Request('POST', target.endpoint)
    ..headers.addAll({
      'content-type': 'application/json',
      'accept': 'application/json',
      ...target.headers,
      if (target.apiKey.isNotEmpty) 'authorization': 'Bearer ${target.apiKey}',
    })
    ..body = jsonEncode(buildVoicePolishBody(target, text, hotwords: hotwords));
  try {
    final response = await client.send(request).timeout(timeout);
    if (response.statusCode != 200) {
      await response.stream.listen((_) {}).cancel();
      return null;
    }
    final bytes = await _readBounded(response.stream, polishMaxResponseBytes).timeout(timeout);
    if (bytes == null) return null;
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) return null;
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) return null;
    final message = (choices.first as Map)['message'];
    if (message is! Map || message['content'] is! String) return null;
    return cleanPolishedText(message['content'] as String, sourceLength: text.length);
  } on Object {
    return null;
  }
}

Future<Uint8List?> _readBounded(http.ByteStream stream, int limit) async {
  final chunks = <List<int>>[];
  var length = 0;
  await for (final chunk in stream) {
    length += chunk.length;
    if (length > limit) return null;
    chunks.add(chunk);
  }
  final out = Uint8List(length);
  var offset = 0;
  for (final chunk in chunks) {
    out.setAll(offset, chunk);
    offset += chunk.length;
  }
  return out;
}
