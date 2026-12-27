// Microsoft Edge's online read-aloud voice (Edge TTS): no API key, but needs
// network. The protocol is a WebSocket to speech.platform.bing.com with
// speech.config + an SSML request and MP3 audio frames back; the service's
// Sec-MS-GEC token is derived from the current 5-minute window.
//
// Ported from the open-source edge-tts client (rany2/edge-tts, DRM v2 token
// generation); this file is pure Dart so it can be exercised on its own.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// The built-in Edge voice: Chinese female Xiaoxiao.
const edgeVoice = 'zh-CN-XiaoxiaoNeural';

/// The Chinese voices the settings page offers, Xiaoxiao first (the default).
const edgeVoices = [
  edgeVoice,
  'zh-CN-XiaoyiNeural',
  'zh-CN-YunxiNeural',
  'zh-CN-YunyangNeural',
  'zh-CN-YunjianNeural',
  'zh-CN-YunxiaNeural',
];

/// Reading speeds, as SSML `rate` percentages (0 = normal).
const edgeRates = [-20, 0, 25, 50, 100];

const _trustedClientToken = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
const _chromiumFullVersion = '143.0.3650.75';
const _secMsGecVersion = '2-$_chromiumFullVersion';

class EdgeTtsError implements Exception {
  const EdgeTtsError(this.reason);
  final String reason;

  @override
  String toString() => 'EdgeTtsError($reason)';
}

/// Raw MP3 bytes for [text], spoken in [voice] (defaults to Xiaoxiao).
Future<Uint8List> edgeSynthesize(
  String text, {
  String voice = edgeVoice,
  int ratePercent = 0,
  Duration timeout = const Duration(seconds: 20),
  Stream<void>? stopped,
  DateTime? now,
  Uri? endpoint,
}) async {
  final cleaned = _edgeText(text);
  if (cleaned.isEmpty) throw const EdgeTtsError('empty text');
  final wsUrl = (endpoint ?? _edgeEndpoint(now: now)).toString();
  final WebSocket socket;
  final client = HttpClient()..userAgent = _edgeUserAgent;
  try {
    socket = await WebSocket.connect(
      wsUrl,
      headers: _edgeHeaders(),
      customClient: client,
      compression: CompressionOptions.compressionOff,
    ).timeout(timeout);
  } on TimeoutException {
    client.close(force: true);
    throw const EdgeTtsError('timeout');
  } on Object catch (error) {
    client.close(force: true);
    throw EdgeTtsError(error.toString().split('\n').first);
  }

  var cancelled = false;
  final stop = stopped?.listen((_) {
    cancelled = true;
    unawaited(socket.close());
  });
  final audio = BytesBuilder(copy: false);
  var turnEnded = false;
  var audioReceived = false;
  try {
    socket.add(_configMessage());
    socket.add(_ssmlMessage(cleaned, voice, ratePercent));
    await for (final frame in socket.timeout(timeout)) {
      if (frame is String) {
        final path = _headerOf(frame, 'Path');
        if (path == 'turn.end') {
          turnEnded = true;
          break;
        }
        continue;
      }
      if (frame is! List<int>) continue;
      final bytes = frame is Uint8List ? frame : Uint8List.fromList(frame);
      if (bytes.length < 2) throw const EdgeTtsError('bad audio frame');
      final headerLength = (bytes[0] << 8) | bytes[1];
      if (headerLength + 2 > bytes.length) throw const EdgeTtsError('bad audio frame');
      final head = utf8.decode(bytes.sublist(2, 2 + headerLength), allowMalformed: true);
      if (_headerOf(head, 'Path') != 'audio') continue;
      final data = bytes.sublist(2 + headerLength);
      if (data.isEmpty) continue;
      audioReceived = true;
      audio.add(data);
    }
  } on TimeoutException {
    throw const EdgeTtsError('timeout');
  } finally {
    await stop?.cancel();
    unawaited(socket.close().catchError((Object _) {}));
    client.close(force: true);
  }
  if (cancelled) throw const EdgeTtsError('cancelled');
  if (!turnEnded) throw const EdgeTtsError('connection closed before turn.end');
  if (!audioReceived) throw const EdgeTtsError('no audio');
  return audio.takeBytes();
}

Uri _edgeEndpoint({DateTime? now}) {
  final connId = _hex(16).toLowerCase();
  return Uri(
    scheme: 'wss',
    host: 'speech.platform.bing.com',
    port: 443,
    path: '/consumer/speech/synthesize/readaloud/edge/v1',
    queryParameters: {
      'TrustedClientToken': _trustedClientToken,
      'ConnectionId': connId,
      'Sec-MS-GEC': generateEdgeSecMsGec(now),
      'Sec-MS-GEC-Version': _secMsGecVersion,
    },
  );
}

const _edgeUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0';

Map<String, dynamic> _edgeHeaders() => {
  'Pragma': 'no-cache',
  'Cache-Control': 'no-cache',
  'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
  'Accept-Language': 'en-US,en;q=0.9',
  'Cookie': 'muid=${_hex(16)};',
};

String _configMessage() =>
    'X-Timestamp:${_dateString()}\r\n'
    'Content-Type:application/json; charset=utf-8\r\n'
    'Path:speech.config\r\n\r\n'
    '{"context":{"synthesis":{"audio":{"metadataoptions":{"sentenceBoundaryEnabled":"true","wordBoundaryEnabled":"false"},"outputFormat":"audio-24khz-48kbitrate-mono-mp3"}}}}\r\n';

String _ssmlMessage(String text, String voice, int ratePercent) {
  final requestId = _hex(16).toLowerCase();
  final rate = '${ratePercent < 0 ? '' : '+'}$ratePercent%';
  final ssml =
      "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'>"
      "<voice name='$voice'>"
      "<prosody pitch='+0Hz' rate='$rate' volume='+0%'>${_xmlEscape(text)}</prosody>"
      '</voice></speak>';
  return 'X-RequestId:$requestId\r\n'
      'Content-Type:application/ssml+xml\r\n'
      'X-Timestamp:${_dateString()}Z\r\n'
      'Path:ssml\r\n\r\n'
      '$ssml';
}

String _dateString() {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final now = DateTime.now().toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${days[now.weekday - 1]} ${months[now.month - 1]} ${two(now.day)} ${now.year} '
      '${two(now.hour)}:${two(now.minute)}:${two(now.second)} GMT+0000 (Coordinated Universal Time)';
}

String? _headerOf(String raw, String name) {
  for (final line in raw.split('\r\n')) {
    final index = line.indexOf(':');
    if (index <= 0) continue;
    if (line.substring(0, index).trim().toLowerCase() == name.toLowerCase()) {
      return line.substring(index + 1).trim();
    }
  }
  return null;
}

String _edgeText(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    if ((rune >= 0 && rune <= 8) || (rune >= 11 && rune <= 12) || (rune >= 14 && rune <= 31)) {
      buffer.writeCharCode(0x20);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().trim();
}

String _xmlEscape(String text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _hex(int bytes) {
  final random = Random.secure();
  final out = StringBuffer();
  for (var i = 0; i < bytes; i++) {
    out.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

// ── Sec-MS-GEC (DRM v2) token ──────────────────────────────────────────────

/// The current 5-minute window's token for a request at [now] (UTC).
/// A fixed-window [now] returns the same value as edge-tts's
/// generate_sec_ms_gec_v2(time.time()).
String generateEdgeSecMsGec([DateTime? now]) {
  final seconds = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch / 1000.0;
  var ticks = seconds + 11644473600.0;
  ticks -= ticks % 300.0;
  ticks *= 1000000000.0 / 100.0;
  final salt = utf8.encode('${ticks.toStringAsFixed(0)}$_trustedClientToken');
  final (cs64, sha) = _tokenHash(salt);
  return '$cs64-$sha';
}

const _u32Mask = 0xFFFFFFFF;
const _sha256Initial = <int>[
  0x6A09E667, 0xBB67AE85, 0x3C6EF372, 0xA54FF53A,
  0x510E527F, 0x9B05688C, 0x1F83D9AB, 0x5BE0CD19,
];
const _sha256State = <int>[
  0xFD9FBEA2, 0x91243CE7, 0xBE499094, 0xCD2E1E0A,
  0x6C006F49, 0x04BD35AB, 0xFEB0A7E4, 0x03EFFBD2,
];
const _sha256Schedule = <int>[
  0xEB24BF9E, 0x1558691F, 0xA0C09EE2, 0x0CFA32BA,
  0xA622EE8C, 0xD1DD9491, 0xC0DD25A0, 0xF9E70AB6,
  0xF0C31573, 0x7058CE4E, 0x7188E606, 0x00E5AB33,
  0xD258B060, 0x72766564,
];
const _sha256RoundConstants = <int>[
  0x428A2F98, 0x71374491, 0xB5C0FBCF, 0xE9B5DBA5,
  0x3956C25B, 0x59F111F1, 0x923F82A4, 0xAB1C5ED5,
  0xD807AA98, 0x12835B01, 0x243185BE, 0x550C7DC3,
  0x72BE5D74, 0x80DEB1FE, 0x9BDC06A7, 0xC19BF174,
  0xE49B69C1, 0xEFBE4786, 0x0FC19DC6, 0x240CA1CC,
  0x2DE92C6F, 0x4A7484AA, 0x5CB0A9DC, 0x76F988DA,
  0x983E5152, 0xA831C66D, 0xB00327C8, 0xBF597FC7,
  0xC6E00BF3, 0xD5A79147, 0x06CA6351, 0x14292967,
  0x27B70A85, 0x2E1B2138, 0x4D2C6DFC, 0x53380D13,
  0x650A7354, 0x766A0ABB, 0x81C2C92E, 0x92722C85,
  0xA2BFE8A1, 0xA81A664B, 0xC24B8B70, 0xC76C51A3,
  0xD192E819, 0xD6990624, 0xF40E3585, 0x106AA070,
  0x19A4C116, 0x1E376C08, 0x2748774C, 0x34B0BCB5,
  0x391C0CB3, 0x4ED8AA4A, 0x5B9CCA4F, 0x682E6FF3,
  0x748F82EE, 0x78A5636F, 0x84C87814, 0x8CC70208,
  0x90BEFFFA, 0xA4506CEB, 0xBEF9A3F7, 0xC67178F2,
];
const _sha256BlockConstants = <int>[
  0x428A2F98, 0x71374491, 0xB5C0FBCF, 0xE9B5DBA5,
  0x3956C25B, 0x59F111F1, 0x923F82A4, 0xAB1C5ED5,
  0xD807AA98, 0x12835B01, 0x243185BE, 0x550C7DC3,
  0x72BE5D74, 0x80DEB1FE, 0xC9DC06A7, 0xC19BF174,
  0xE49B69C1, 0xEFBE4786, 0x0FC19DC6, 0x240CA1CC,
  0x2DE92C6F, 0x4A7484AA, 0x5CB0A9DC, 0x76F988DA,
  0x983E5152, 0xA831C66D, 0xB00327C8, 0xBF597FC7,
  0xC6E00BF3, 0xD5A79147, 0x06CA6351, 0x14292967,
  0x27B70A85, 0x2E1B2138, 0x4D2C6DFC, 0x53380D13,
  0x650A7354, 0x766A0ABB, 0x81C2C92E, 0x92722C85,
  0xA2BFE8A1, 0xA81A664B, 0xC24B8B70, 0xC76C51A3,
  0xD192E819, 0xD6990624, 0xF40E3585, 0x106AA070,
  0x19A4C116, 0x1E376C08, 0x2748774C, 0x34B0BCB5,
  0x391C0CB3, 0x4ED8AA4A, 0x5B9CCA4F, 0x682E6FF3,
  0x748F82EE, 0x78A5636F, 0x84C87814, 0x8CC70208,
  0x90BEFFFA, 0xA4506CEB, 0xBEF9A3F7, 0xC67178F2,
];
const _sha256Adjustment = 0xC9DC06A7;
const _sigma0Adjustment = 0x059C0B80;
const _sigma1Adjustment = 0x000B92C0;
const _cs64Coefficients = <(int, int)>[
  (0xE82E91B1, 0xB32700D0), (0x44DE24C6, 0x88DFF51D),
  (0x3BEB65BC, 0x29514038), (0xC89C5933, 0xB328CBDF),
  (0x8D1EC211, 0xD405B4D5), (0x314EF5D5, 0x26E55F3C),
  (0xE92491B1, 0x607801C6), (0xF0A5B9D5, 0x82B2C1FB),
  (0x06064CF3, 0xFA51A3DA), (0xDA79FA60, 0x207CC464),
  (0xBED20560, 0x3C3C74F3), (0x89F9C9F8, 0xD2D14B61),
  (0x35FA38C6, 0xBB04A2C1), (0xCB49E3C6, 0xC5626167),
];
const _cs64Factor = 0x82893933;
const _cs64Adjustment0 = 0xF2F90B1A;
const _cs64Adjustment1 = 0x0B1A0000;
final _bigMask = BigInt.from(_u32Mask);

int _rotateLeft16(int value) {
  final v = value & _u32Mask;
  return ((v << 16) | (v >> 16)) & _u32Mask;
}

List<int> _wordsLe4Even(List<int> data) {
  final pad = (4 - data.length % 4) % 4;
  final bytes = [...data, ...List.filled(pad, 0)];
  final words = <int>[];
  for (var i = 0; i < bytes.length; i += 4) {
    words.add(bytes[i] | (bytes[i + 1] << 8) | (bytes[i + 2] << 16) | (bytes[i + 3] << 24));
  }
  if (words.length.isOdd) words.add(0);
  return words;
}

int _mul32(int a, int b) => ((BigInt.from(a & _u32Mask) * BigInt.from(b & _u32Mask)) & _bigMask).toInt();

int _sigma0(int value) =>
    ((value >> 7) ^ ((value << 25) & _u32Mask) ^ (value >> 18) ^ ((value << 14) & _u32Mask) ^ (value >> 3)) & _u32Mask;

int _sigma1(int value) =>
    ((value >> 17) ^ ((value << 15) & _u32Mask) ^ (value >> 19) ^ ((value << 13) & _u32Mask) ^ (value >> 10)) & _u32Mask;

int _rotr(int x, int n) => ((x >> n) | ((x << (32 - n)) & _u32Mask)) & _u32Mask;

List<int> _sha256Rounds(List<int> state, List<int> words, {int firstRound = 0}) {
  var a = state[0], b = state[1], c = state[2], d = state[3];
  var e = state[4], f = state[5], g = state[6], h = state[7];
  final constants = firstRound == 14 ? _sha256BlockConstants : _sha256RoundConstants;
  for (var i = firstRound; i < 64; i++) {
    final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
    final ch = g ^ (e & (f ^ g));
    final t1 = (h + s1 + ch + constants[i] + words[i]) & _u32Mask;
    final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
    final maj = (a & b) | (c & (a | b));
    final t2 = (s0 + maj) & _u32Mask;
    h = g;
    g = f;
    f = e;
    e = (d + t1) & _u32Mask;
    d = c;
    c = b;
    b = a;
    a = (t1 + t2) & _u32Mask;
  }
  return [a, b, c, d, e, f, g, h];
}

void _expandSha256Schedule(List<int> words, int firstWord) {
  for (var i = firstWord; i < 64; i++) {
    final x = words[i - 2], y = words[i - 15];
    final sigma1 = ((x >> 17) ^ ((x << 15) & _u32Mask) ^ (x >> 19) ^ ((x << 13) & _u32Mask) ^ (x >> 10)) & _u32Mask;
    final sigma0 = ((y >> 7) ^ ((y << 25) & _u32Mask) ^ (y >> 18) ^ ((y << 14) & _u32Mask) ^ (y >> 3)) & _u32Mask;
    words.add((sigma1 + words[i - 7] + sigma0 + words[i - 16]) & _u32Mask);
  }
}

int _fromBigEndian(List<int> data, int start, int length) {
  var value = 0;
  for (var i = 0; i < length; i++) {
    value = (value << 8) | data[start + i];
  }
  return value;
}

List<int> _sha256Init(List<int> data) {
  final words = <int>[...List.filled(14, 0), _fromBigEndian(data, 0, 3), _fromBigEndian(data, 3, 4)];
  for (var i = 16; i < 30; i++) {
    var value = _sha256Schedule[i - 16];
    if (i - 2 >= 14) value += i == 16 ? (_sigma1(words[i - 2]) ^ _sigma1Adjustment) : _sigma1(words[i - 2]);
    if (i - 7 >= 14) value += words[i - 7];
    if (i - 15 >= 14) value += i == 29 ? (_sigma0(words[i - 15]) ^ _sigma0Adjustment) : _sigma0(words[i - 15]);
    words.add(value & _u32Mask);
  }
  words.add(
    (_sigma1(words[28]) + words[23] + _sigma0(words[15]) + words[14] + _sha256Adjustment - _sha256RoundConstants[14]) &
        _u32Mask,
  );
  _expandSha256Schedule(words, 31);
  final working = _sha256Rounds(_sha256State, words, firstRound: 14);
  return [for (var i = 0; i < 8; i++) (_sha256Initial[i] + working[i]) & _u32Mask];
}

List<int> _sha256Digest(List<int> data) {
  if (data.length < 7) throw ArgumentError('Token salt must contain at least seven bytes');
  final length = 57 + data.length;
  final padded = <int>[...data.sublist(7), 0x80];
  final zeros = ((55 - length) % 64 + 64) % 64;
  padded.addAll(List.filled(zeros, 0));
  final bits = length * 8;
  for (var shift = 56; shift >= 0; shift -= 8) {
    padded.add((bits >> shift) & 0xFF);
  }
  var state = _sha256Init(data.sublist(0, 7));
  for (var offset = 0; offset < padded.length; offset += 64) {
    final words = <int>[
      for (var i = 0; i < 16; i++)
        (padded[offset + i * 4] << 24) |
            (padded[offset + i * 4 + 1] << 16) |
            (padded[offset + i * 4 + 2] << 8) |
            padded[offset + i * 4 + 3],
    ];
    _expandSha256Schedule(words, 16);
    final working = _sha256Rounds(state, words);
    state = [for (var i = 0; i < 8; i++) (state[i] + working[i]) & _u32Mask];
  }
  return [
    for (final value in state)
      for (var shift = 24; shift >= 0; shift -= 8) (value >> shift) & 0xFF,
  ];
}

(int, int) _cs64Digest(List<int> data, List<int> digest) {
  var keyA = digest[0] | (digest[1] << 8) | (digest[2] << 16) | (digest[3] << 24);
  var keyB = digest[4] | (digest[5] << 8) | (digest[6] << 16) | (digest[7] << 24);
  keyA |= 1;
  keyB |= 1;
  final factors = [_mul32(keyA, _cs64Factor), _mul32(keyB, _cs64Factor)];
  final terms = [
    for (var i = 0; i < _cs64Coefficients.length; i++)
      _mul32(_cs64Coefficients[i].$1, factors[i % 2]),
  ];
  final offsets = [for (final coefficient in _cs64Coefficients) coefficient.$2];
  final words = _wordsLe4Even([0, ...data]);
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    var term = _mul32(word, i.isEven ? keyA : keyB);
    var offset = _mul32(_rotateLeft16(word), i.isEven ? 0xEF0569FB : 0xC31713DB);
    if (i == 0) {
      term = (term + _mul32(_cs64Adjustment0, factors[0])) & _u32Mask;
      offset = (offset + _cs64Adjustment1) & _u32Mask;
    }
    terms.add(term & _u32Mask);
    offsets.add(offset & _u32Mask);
  }
  var swapAcc = 0, swapLast = 0, state = 0, acc = 0;
  for (var i = 0; i < terms.length; i += 2) {
    final x = terms[i], y = terms[i + 1];
    var t = _rotateLeft16((offsets[i] + x) & _u32Mask);
    var q = _mul32(t, 0x76F50F34);
    swapAcc = (swapAcc + ((_mul32(_rotateLeft16(q), 0xC3EFEA97) + q) & _u32Mask)) & _u32Mask;
    t = _rotateLeft16((offsets[i + 1] + y) & _u32Mask);
    q = _mul32(t, 0x1881CE3C);
    swapLast = (_mul32(_rotateLeft16(q), 0x35BD1EC9) + q) & _u32Mask;
    swapAcc = (swapAcc + swapLast) & _u32Mask;

    state = (_mul32(state, keyA) + x) & _u32Mask;
    state = _mul32(_rotateLeft16(state), 0xCF98B111);
    state = _mul32(_rotateLeft16(state), 0x87085B9F);
    state = _mul32(_rotateLeft16(state), 0x12CEB96D);
    state = _mul32(_rotateLeft16(state), 0x257E1D83);
    acc = (acc + state) & _u32Mask;
    t = (_mul32(state, keyB) + y) & _u32Mask;
    t = _mul32(_rotateLeft16(t), 0xA27416F5);
    t = _mul32(_rotateLeft16(t), 0xD38396FF);
    state = _mul32(_rotateLeft16(_mul32(_rotateLeft16(t), 0x7C932B89)), 0xBFA49F69);
    acc = (acc + state) & _u32Mask;
  }
  return ((swapLast ^ state) & _u32Mask, (swapAcc ^ acc) & _u32Mask);
}

(String, String) _tokenHash(List<int> data) {
  final digest = _sha256Digest(data);
  final (a, b) = _cs64Digest(data, digest);
  String hexByte(int byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase();
  final cs64 = [
    for (final word in [a, b])
      for (var shift = 0; shift < 32; shift += 8) hexByte((word >> shift) & 0xFF),
  ].join();
  final sha = digest.map(hexByte).join();
  return (cs64, sha);
}
