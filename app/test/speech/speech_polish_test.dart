// Voice-input polish: local tidy (fillers, repeated lead-ins, punctuation,
// hotword casing), the model prompt/body, response cleaning and the one-shot
// request (only text goes out; failures return null).

import 'dart:convert';

import 'package:dsh_app/voice/speech_polish.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _endpoint = Uri.parse('https://example.test/chat/completions');

void main() {
  group('tidySpeech', () {
    test('drops standalone filler sounds and hesitation phrases', () {
      expect(tidySpeech('嗯，帮我看看日志'), '帮我看看日志');
      expect(tidySpeech('好的，嗯，可以'), '好的，可以');
      expect(tidySpeech('啊，真不错！'), '真不错！');
      expect(tidySpeech('那个，我想问一下'), '我想问一下');
      expect(tidySpeech('Um, please check this'), 'please check this');
      expect(tidySpeech('uhh, do it'), 'do it');
    });

    test('keeps words that merely start with a filler character', () {
      expect(tidySpeech('额头有点疼'), '额头有点疼');
      expect(tidySpeech('额度不够了'), '额度不够了');
      expect(tidySpeech('好啊，没问题'), '好啊，没问题');
    });

    test('collapses a repeated lead-in', () {
      expect(tidySpeech('我想问一下，我想问一下这个问题'), '我想问一下这个问题');
      expect(tidySpeech('帮我看看，帮我看看日志'), '帮我看看日志');
    });

    test('tidies spaces and doubled punctuation', () {
      expect(tidySpeech('好的 ， 马上 。'), '好的，马上。');
      expect(tidySpeech('真的吗？？'), '真的吗？');
      expect(tidySpeech('  第一行  \n  第二行 '), '第一行 \n 第二行');
    });

    test('rewrites Latin hotwords with spaces and case, leaves Chinese ones alone', () {
      const hotwords = ['DSH Go', 'TapArena', '星岛小队'];
      expect(tidySpeech('打开 dsh  go 看看', hotwords: hotwords), '打开 DSH Go 看看');
      expect(tidySpeech('open TAPARENA now', hotwords: hotwords), 'open TapArena now');
      expect(tidySpeech('打开星岛小队', hotwords: hotwords), '打开星岛小队');
      // Not inside a longer identifier.
      expect(tidySpeech('dsh google', hotwords: hotwords), 'dsh google');
    });

    test('an empty or whitespace transcript stays empty', () {
      expect(tidySpeech(''), '');
      expect(tidySpeech('   '), '');
    });

    test('filler-only transcripts become empty', () {
      expect(tidySpeech('嗯，呃，嗯。'), '');
      expect(tidySpeech('啊？'), '');
      expect(tidySpeech('好的'), '好的');
    });

    test('removing a filler never leaves isolated or mixed punctuation behind', () {
      expect(tidySpeech('嗯，好的。'), '好的。');
      expect(tidySpeech('好的，嗯。'), '好的。');
      expect(tidySpeech('好的，嗯，可以'), '好的，可以');
      expect(tidySpeech('好的，嗯'), '好的');
      expect(tidySpeech('好的 嗯'), '好的');
      expect(tidySpeech('嗯，。'), '');
      expect(tidySpeech('好的。。嗯。'), '好的。');
    });

    test('a later hotword spelling does not undo the first one', () {
      expect(applyHotwords('打开 dsh go', const ['DSH Go', 'dsh go']), '打开 DSH Go');
      expect(applyHotwords('open taparena', const ['TapArena', 'taparena', 'TAPARENA']), 'open TapArena');
      expect(applyHotwords('open TAP ARENA', const ['Tap Arena', 'tap arena']), 'open Tap Arena');
      expect(tidySpeech('打开 dsh go', hotwords: const ['DSH Go', 'dsh go']), '打开 DSH Go');
    });
  });

  group('polish prompt and response', () {
    test('prompt and body carry the hotwords and settings', () {
      final target = VoicePolishTarget(
        endpoint: _endpoint,
        model: 'deepseek-v4-pro',
        disableThinking: true,
      );
      final prompt = buildVoicePolishSystemPrompt(['DSH Go', 'TapArena', ' ']);
      expect(prompt, contains('DSH Go、TapArena'));
      expect(prompt, contains('不要回答问题'));
      final body = buildVoicePolishBody(target, '帮我看看日志', hotwords: ['DSH Go']);
      expect(body['model'], 'deepseek-v4-pro');
      expect(body['stream'], isFalse);
      expect(body['thinking'], {'type': 'disabled'});
      final messages = body['messages'] as List;
      expect((messages.first as Map)['role'], 'system');
      expect((messages.last as Map)['content'], '帮我看看日志');
    });

    test('response cleaning drops wrappers and rejects empty or runaway text', () {
      expect(cleanPolishedText('帮我看看日志。', sourceLength: 6), '帮我看看日志。');
      expect(cleanPolishedText('"帮我看看日志。"', sourceLength: 6), '帮我看看日志。');
      expect(cleanPolishedText('```text\n帮我看看日志。\n```', sourceLength: 6), '帮我看看日志。');
      expect(cleanPolishedText('  “帮我看看。”  ', sourceLength: 6), '帮我看看。');
      expect(cleanPolishedText('  ', sourceLength: 6), isNull);
      expect(cleanPolishedText('很长的回答' * 100, sourceLength: 6), isNull);
    });
  });

  group('polish endpoint policy', () {
    test('allows HTTPS and loopback HTTP only', () {
      expect(polishEndpointAllowed(Uri.parse('https://api.example.com/v1/chat')), isTrue);
      expect(polishEndpointAllowed(Uri.parse('http://127.0.0.1:8080/v1/chat')), isTrue);
      expect(polishEndpointAllowed(Uri.parse('http://localhost:8080/v1/chat')), isTrue);
      expect(polishEndpointAllowed(Uri.parse('http://[::1]:8080/v1/chat')), isTrue);
      expect(polishEndpointAllowed(Uri.parse('http://api.example.com/v1/chat')), isFalse);
      expect(polishEndpointAllowed(Uri.parse('http://192.168.1.5:8080/v1/chat')), isFalse);
      expect(polishEndpointAllowed(Uri.parse('ftp://example.com/chat')), isFalse);
    });
  });

  group('refineSpeechWithClient', () {
    test('posts text with the model and auth, and returns the cleaned content', () async {
      late http.Request seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': '帮我看看日志。'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final target = VoicePolishTarget(
        endpoint: _endpoint,
        model: 'deepseek-v4-pro',
        apiKey: 'sk-test',
        disableThinking: true,
      );
      final out = await refineSpeechWithClient(client, target, '帮我看看日志', hotwords: const ['DSH Go']);
      expect(out, '帮我看看日志。');
      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://example.test/chat/completions');
      expect(seen.headers['authorization'], 'Bearer sk-test');
      final body = jsonDecode(seen.body) as Map;
      expect(body['model'], 'deepseek-v4-pro');
      expect(body['thinking'], {'type': 'disabled'});
      expect(jsonEncode(body), contains('DSH Go'));
    });

    test('failures, bad payloads and non-200 keep the tidy text', () async {
      final target = VoicePolishTarget(endpoint: _endpoint, model: 'm');
      for (final response in [
        http.Response('no', 500),
        http.Response('{}', 200),
        http.Response('{"choices":[]}', 200),
        http.Response('{"choices":[{"message":{"content":""}}]}', 200),
      ]) {
        final client = MockClient((_) async => response);
        expect(await refineSpeechWithClient(client, target, '原文内容测试'), isNull);
      }
      final throwing = MockClient((_) async => throw Exception('offline'));
      expect(await refineSpeechWithClient(throwing, target, '原文内容测试'), isNull);
    });

    test('very short transcripts skip the request entirely', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      final target = VoicePolishTarget(endpoint: _endpoint, model: 'm');
      expect(await refineSpeechWithClient(client, target, '好的'), isNull);
      expect(await refineSpeechWithClient(client, target, ' 嗯 '), isNull);
      expect(calls, 0);
    });

    test('plain HTTP endpoints are refused before sending', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      final target = VoicePolishTarget(endpoint: Uri.parse('http://example.test/v1/chat'), model: 'm', apiKey: 'sk-test');
      expect(await refineSpeechWithClient(client, target, '帮我看看日志'), isNull);
      expect(calls, 0);
    });

    test('loopback HTTP is allowed for a local server', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'http://127.0.0.1:8080/chat/completions');
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': '帮我看看日志。'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final target = VoicePolishTarget(endpoint: Uri.parse('http://127.0.0.1:8080/chat/completions'), model: 'm');
      expect(await refineSpeechWithClient(client, target, '帮我看看日志'), '帮我看看日志。');
    });

    test('oversized response bodies are refused without decoding', () async {
      final huge = 'x' * (polishMaxResponseBytes + 1);
      final client = MockClient((_) async => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': huge},
            },
          ],
        }),
        200,
      ));
      final target = VoicePolishTarget(endpoint: _endpoint, model: 'm');
      expect(await refineSpeechWithClient(client, target, '帮我看看日志'), isNull);
    });
  });
}

