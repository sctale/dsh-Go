// The model behind 语音识别润色: one short request on the current model route.
// It is best effort: the DeepSeek official API key from 设置, or a custom
// OpenAI-compatible provider whose key is in this phone's vault. Everything
// else (signed-in account only, remote hosts, other protocols, failures) keeps
// the locally tidied transcript without disturbing dictation.

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../phone/operator/phone_operator_config.dart' show phoneOperatorEndpoint;
import '../voice/speech_polish.dart';
import 'chat_state.dart';
import 'connection_state.dart';
import 'hosts_state.dart';
import 'models_state.dart';
import 'provider_keys.dart';
import 'sessions_state.dart';
import 'settings_state.dart';

typedef SpeechRefiner = Future<String?> Function(String text, {required List<String> hotwords});

final voicePolishHttpProvider = Provider<http.Client Function()>((ref) => http.Client.new);

final speechRefinerProvider = Provider<SpeechRefiner>((ref) {
  return (text, {required hotwords}) async {
    final target = await resolveVoicePolishTarget(ref);
    if (target == null || !ref.mounted) return null;
    final client = ref.read(voicePolishHttpProvider)();
    try {
      return await refineSpeechWithClient(client, target, text, hotwords: hotwords);
    } finally {
      client.close();
    }
  };
});

/// Whether dictation polish can reach a model right now; false means only the
/// local tidy runs. Watches every input the target resolution reads.
final voicePolishAvailableProvider = FutureProvider.autoDispose<bool>((ref) async {
  ref.watch(settingsProvider.select((s) => s.apiKey));
  ref.watch(activeHostProvider);
  ref.watch(activeConnectionProvider);
  ref.watch(pendingModelProvider);
  ref.watch(currentSessionProvider);
  try {
    return await resolveVoicePolishTarget(ref) != null;
  } on Object {
    return false;
  }
});

const _officialDeepSeek = 'deepseek-official';
const _accountDeepSeek = 'deepseek-account';

Future<VoicePolishTarget?> resolveVoicePolishTarget(Ref ref) async {
  await ref.read(settingsProvider.notifier).ready();
  if (!ref.mounted) return null;
  final settings = ref.read(settingsProvider);
  ModelSelection? selection;
  final session = ref.read(currentSessionProvider);
  if (session != null) {
    try {
      selection = ref.read(chatProvider(session)).model;
    } on Object {
      selection = null;
    }
  }
  selection ??= ref.read(pendingModelProvider);
  // A settings-only check (availability hint) must not start a catalog fetch.
  final catalog = ref.exists(modelCatalogProvider) ? ref.read(modelCatalogProvider).value : null;
  selection ??= catalog?.defaultSelection;
  final provider = selection?.provider;
  String? model = selection?.model;
  if (model == null || model.trim().isEmpty) {
    final official = catalog?.groups.expand((g) => g.models).where((m) => m.provider == _officialDeepSeek).firstOrNull;
    model = official?.id;
  }
  if (model == null || model.trim().isEmpty) return null;

  if (provider == null || provider == _officialDeepSeek || provider == _accountDeepSeek) {
    final key = settings.apiKey.trim();
    if (key.isEmpty) return null;
    return VoicePolishTarget(
      endpoint: Uri.parse('https://api.deepseek.com/chat/completions'),
      model: model,
      apiKey: key,
      disableThinking: true,
    );
  }

  // A custom provider: only its own configured endpoint, and only a key kept
  // on this phone (remote hosts and engine-only keys stay on the host).
  if (!ref.read(activeHostProvider).isLocal) return null;
  final client = ref.read(activeConnectionProvider).value?.client;
  if (client == null) return null;
  final section = await client.settingsSection(piAiSettingsNs);
  if (section == null || !ref.mounted) return null;
  final profile = ProviderSettings.fromSection(section).byRoute(provider);
  if (profile == null || profile.protocol != ProviderApi.openaiCompletions) return null;
  final base = profile.baseUrl?.trim() ?? '';
  if (base.isEmpty) return null;
  final endpoint = phoneOperatorEndpoint(ProviderApi.openaiCompletions, base);
  if (endpoint == null || !polishEndpointAllowed(endpoint)) return null;
  final key = (await ref.read(providerKeyVaultProvider).readAll())[profile.route]?.trim() ?? '';
  if (key.isEmpty || !ref.mounted) return null;
  return VoicePolishTarget(endpoint: endpoint, model: model, apiKey: key, headers: profile.headers);
}
