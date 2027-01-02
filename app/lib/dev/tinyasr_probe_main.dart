// Manual smoke probe for the built-in TinyASR native path (not a product screen).
// Build the x64 debug flavor with this target, install on an emulator, grant
// RECORD_AUDIO, launch and read `TINYASR_PROBE` lines from logcat. It loads the
// bundled model, runs two silent sessions (cold load, then cached model) and
// prints the returned transcripts or the error.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('dsh/voice');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Probe());
}

class _Probe extends StatefulWidget {
  const _Probe();

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  String _status = 'running';

  @override
  void initState() {
    super.initState();
    const EventChannel('dsh/voice/events').receiveBroadcastStream().listen((event) {
      // ignore: avoid_print
      print('TINYASR_PROBE event=$event');
    });
    unawaited(_run());
  }

  Future<void> _run() async {
    // ignore: avoid_print
    print('TINYASR_PROBE begin');
    try {
      final caps = await _channel.invokeMapMethod<String, Object?>('capabilities');
      // ignore: avoid_print
      print('TINYASR_PROBE caps=$caps');
      final permission = await _channel.invokeMethod<String>('requestPermission');
      if (permission != 'granted') {
        // ignore: avoid_print
        print('TINYASR_PROBE permission=$permission');
        if (mounted) setState(() => _status = 'permission $permission');
        return;
      }
      for (var run = 1; run <= 2; run++) {
        final watch = Stopwatch()..start();
        await _channel.invokeMethod<void>('startTinyAsr', {
          'language': 'zh-Hans',
          'sessionId': run,
          'maxSeconds': 5,
        });
        await Future<void>.delayed(const Duration(milliseconds: 2500));
        final text = await _channel.invokeMethod<String>('stopTinyAsr');
        // ignore: avoid_print
        print('TINYASR_PROBE run=$run ms=${watch.elapsedMilliseconds} text="$text"');
        if (mounted) setState(() => _status = 'OK run=$run "$text"');
      }
      // Verify the length limit also finishes cleanly.
      await _channel.invokeMethod<void>('startTinyAsr', {
        'language': 'zh-Hans',
        'sessionId': 9,
        'maxSeconds': 1,
      });
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      final limited = await _channel.invokeMethod<String>('stopTinyAsr');
      // ignore: avoid_print
      print('TINYASR_PROBE limit text="$limited"');
      if (mounted) setState(() => _status = 'OK all');
    } catch (error) {
      // ignore: avoid_print
      print('TINYASR_PROBE error=$error');
      if (mounted) setState(() => _status = 'ERR $error');
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Center(child: Text(_status, key: const ValueKey('tinyasr-probe-status'))),
    ),
  );
}
