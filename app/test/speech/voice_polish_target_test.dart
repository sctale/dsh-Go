// Voice polish route resolution: DeepSeek official/account routes need the
// API key from settings; model selection falls back to the pending choice;
// without a key or model no target is produced and dictation stays local.

import 'package:dsh_app/state/models_state.dart';
import 'package:dsh_app/state/sessions_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/state/voice_polish.dart';
import 'package:dsh_app/voice/speech_polish.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSettings extends SettingsController {
  _FakeSettings(this.key);

  final String key;

  @override
  AppSettings build() => AppSettings(apiKey: key, loaded: true);

  @override
  Future<void> ready() async {}
}

class _FakePending extends PendingModelController {
  _FakePending(this.selection);

  final ModelSelection? selection;

  @override
  ModelSelection? build() => selection;
}

class _NoSession extends CurrentSessionController {
  @override
  String? build() => null;
}

final _probe = FutureProvider<VoicePolishTarget?>(resolveVoicePolishTarget);

ProviderContainer _container({String apiKey = '', ModelSelection? selection}) => ProviderContainer(
  overrides: [
    settingsProvider.overrideWith(() => _FakeSettings(apiKey)),
    pendingModelProvider.overrideWith(() => _FakePending(selection)),
    currentSessionProvider.overrideWith(_NoSession.new),
    modelCatalogProvider.overrideWith((ref) async => null),
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('official DeepSeek route uses the saved API key with thinking disabled', () async {
    final container = _container(
      apiKey: ' sk-test ',
      selection: const ModelSelection(provider: 'deepseek-official', model: 'deepseek-chat'),
    );
    addTearDown(container.dispose);
    final target = await container.read(_probe.future);
    expect(target, isNotNull);
    expect(target!.endpoint.toString(), 'https://api.deepseek.com/chat/completions');
    expect(target.model, 'deepseek-chat');
    expect(target.apiKey, 'sk-test');
    expect(target.disableThinking, isTrue);
  });

  test('account route without an API key cannot polish', () async {
    final container = _container(
      selection: const ModelSelection(provider: 'deepseek-account', model: 'deepseek-chat'),
    );
    addTearDown(container.dispose);
    expect(await container.read(_probe.future), isNull);
  });

  test('account route falls back to the API key route when a key exists', () async {
    final container = _container(
      apiKey: 'sk-account',
      selection: const ModelSelection(provider: 'deepseek-account', model: 'deepseek-chat'),
    );
    addTearDown(container.dispose);
    final target = await container.read(_probe.future);
    expect(target, isNotNull);
    expect(target!.endpoint.toString(), 'https://api.deepseek.com/chat/completions');
    expect(target.apiKey, 'sk-account');
  });

  test('no model selection anywhere yields no target', () async {
    final container = _container(apiKey: 'sk-test');
    addTearDown(container.dispose);
    expect(await container.read(_probe.future), isNull);
  });
}
