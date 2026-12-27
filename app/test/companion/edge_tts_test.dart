// Edge TTS: the DRM v2 window token matches edge-tts, and the WebSocket
// conversation sends speech.config + SSML (voice and speed) and assembles
// MP3 audio frames.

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

  test('the offered voices keep Xiaoxiao first and include every rate', () {
    expect(edgeVoices.first, edgeVoice);
    expect(edgeVoices, contains('zh-CN-YunxiNeural'));
    expect(edgeRates, [-20, 0, 25, 50, 100]);
  });

  test('edgeSynthesize sends config + SSML and returns the audio frames', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final received = <String>[];
    final audio = Uint8List.fromList([0xFF, 0xF3, 0x64, 0xC4, 1, 2, 3, 4]);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      var count = 0;
      socket.listen((message) {
        if (message is! String) return;
        received.add(message);
        count++;
        if (count != 2) return;
        final head = utf8.encode('Path:audio\r\nContent-Type:audio/mpeg\r\n\r\n');
        final frame = BytesBuilder(copy: false)
          ..add([(head.length >> 8) & 0xFF, head.length & 0xFF])
          ..add(head)
          ..add(audio);
        socket.add(frame.toBytes());
        socket.add('Path:turn.end\r\n\r\n');
      });
    });

    final endpoint = Uri.parse('ws://127.0.0.1:${server.port}/edge');
    final bytes = await edgeSynthesize('你好 & <测试>', endpoint: endpoint);
    expect(bytes, audio);
    expect(received, hasLength(2));
    expect(received[0], contains('Path:speech.config'));
    expect(received[1], contains("name='zh-CN-XiaoxiaoNeural'"));
    expect(received[1], contains("rate='+0%'"));
    expect(received[1], contains('你好 &amp; &lt;测试&gt;'));

    final faster = await edgeSynthesize(
      '换个声音',
      voice: 'zh-CN-YunxiNeural',
      ratePercent: 50,
      endpoint: endpoint,
    );
    expect(faster, audio);
    expect(received, hasLength(4));
    expect(received[3], contains("name='zh-CN-YunxiNeural'"));
    expect(received[3], contains("rate='+50%'"));

    await edgeSynthesize('慢一点', ratePercent: -20, endpoint: endpoint);
    expect(received[5], contains("rate='-20%'"));
  });
}
