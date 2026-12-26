// Edge TTS: the DRM v2 window token matches edge-tts, and the WebSocket
// conversation sends speech.config + SSML and assembles MP3 audio frames.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dsh_app/companion/edge_tts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Sec-MS-GEC matches edge-tts v2 for a fixed time window', () {
    final at = DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000, isUtc: true);
    expect(
      generateEdgeSecMsGec(at),
      '2CD23A2CA0B2595A-F3C846C370E05F9CC83ACC5F995C5F5D87A4D0F14CE8936A0F902E64099E38A2',
    );
  });

  test('edgeSynthesize sends config + SSML and returns the audio frames', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final received = <String>[];
    final audio = Uint8List.fromList([0xFF, 0xF3, 0x64, 0xC4, 1, 2, 3, 4]);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((message) {
        if (message is! String) return;
        received.add(message);
        if (received.length != 2) return;
        final head = utf8.encode('Path:audio\r\nContent-Type:audio/mpeg\r\n\r\n');
        final frame = BytesBuilder(copy: false)
          ..add([(head.length >> 8) & 0xFF, head.length & 0xFF])
          ..add(head)
          ..add(audio);
        socket.add(frame.toBytes());
        socket.add('Path:turn.end\r\n\r\n');
      });
    });

    final bytes = await edgeSynthesize(
      '你好 & <测试>',
      endpoint: Uri.parse('ws://127.0.0.1:${server.port}/edge'),
    );
    expect(bytes, audio);
    expect(received, hasLength(2));
    expect(received[0], contains('Path:speech.config'));
    expect(received[1], contains("name='zh-CN-XiaoxiaoNeural'"));
    expect(received[1], contains('你好 &amp; &lt;测试&gt;'));
  });
}
