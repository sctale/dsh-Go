// Local voice-input options: 语音识别润色 (on by default) and 常用词. Stored
// in plain preferences; the hotwords are only sent with a polish request to
// the current model, never anywhere else.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Splits typed hotwords on new lines, commas or enumeration marks, trims
/// them and drops empties and repeats, keeping the order typed.
List<String> parseVoiceHotwords(String raw) {
  final seen = <String>{};
  final out = <String>[];
  for (final part in raw.split(RegExp(r'[\n\r,，、;；]+'))) {
    final word = part.trim();
    // Latin hotwords are case-insensitive: keep the first spelling typed.
    if (word.isEmpty || !seen.add(word.toLowerCase())) continue;
    out.add(word);
  }
  return out;
}

@immutable
class VoiceInputSettings {
  const VoiceInputSettings({this.polish = true, this.hotwords = const []});

  final bool polish;
  final List<String> hotwords;

  String get hotwordsText => hotwords.join('\n');

  VoiceInputSettings copyWith({bool? polish, List<String>? hotwords}) =>
      VoiceInputSettings(polish: polish ?? this.polish, hotwords: hotwords ?? this.hotwords);
}

class VoiceInputSettingsController extends Notifier<VoiceInputSettings> {
  static const polishKey = 'voice_input_polish_v1';
  static const hotwordsKey = 'voice_input_hotwords_v1';

  late Future<void> _loaded;

  @override
  VoiceInputSettings build() {
    _loaded = _load();
    return const VoiceInputSettings();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final next = VoiceInputSettings(
        polish: prefs.getBool(polishKey) ?? true,
        hotwords: parseVoiceHotwords(prefs.getString(hotwordsKey) ?? ''),
      );
      if (ref.mounted) state = next;
    } on Object {
      // Unreadable preferences: keep the defaults for this run.
    }
  }

  Future<VoiceInputSettings> ready() async {
    await _loaded;
    return state;
  }

  Future<void> setPolish(bool on) async {
    await _loaded;
    if (!ref.mounted) return;
    state = state.copyWith(polish: on);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(polishKey, on);
    } on Object {
      // Kept for this run only.
    }
  }

  Future<void> setHotwords(String raw) async {
    await _loaded;
    if (!ref.mounted) return;
    final words = parseVoiceHotwords(raw);
    state = state.copyWith(hotwords: words);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(hotwordsKey, words.join('\n'));
    } on Object {
      // Kept for this run only.
    }
  }
}

final voiceInputSettingsProvider = NotifierProvider<VoiceInputSettingsController, VoiceInputSettings>(
  VoiceInputSettingsController.new,
);
