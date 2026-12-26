// Community-fork builds (DSH_SELF_UPDATE=false) keep only the built-in DSH
// agent engine: external backends are neither chosen nor listed. Run with
//   flutter test --dart-define=DSH_SELF_UPDATE=false test/agents/dsh_only_test.dart
// In ordinary dev/test builds these cases are skipped.

import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/state/agent_backend_state.dart';
import 'package:dsh_app/state/agent_known_state.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_app/state/model_channels_state.dart';
import 'package:dsh_app/ui/remote/agent_backend_section.dart';
import 'package:dsh_app/ui/remote/agent_engine_bar.dart';
import 'package:dsh_app/ui/remote/agents_page.dart';
import 'package:dsh_app/update/update_config.dart' show dshOnlyAgents;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/support/harness.dart' show testTheme;
import '../shell/golden_harness.dart' show usePhoneSurface;

class _FixedHost extends ActiveHostController {
  @override
  HostRef build() => HostRef.local;
}

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
  overrides: [
    activeHostProvider.overrideWith(_FixedHost.new),
    modelChannelsProvider.overrideWith((ref) async => null),
    ...overrides,
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: testTheme(Brightness.light),
    locale: AppLocale.zhCN,
    supportedLocales: AppLocale.supported,
    localizationsDelegates: const [L10n.delegate, ...GlobalMaterialLocalizations.delegates],
    home: Scaffold(body: home),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    AppLocale.use(AppLocale.zhCN);
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => AppLocale.use(AppLocale.zhCN));

  test(
    'fork builds force the engine to DSH and ignore stored external choices',
    () async {
      final host = HostRef.local;
      SharedPreferences.setMockInitialValues({
        AgentBackendChoiceController.keyFor(host): 'claude',
        StartupAgentController.keyFor(host): 'codex',
      });
      final container = ProviderContainer(overrides: [activeHostProvider.overrideWith(_FixedHost.new)]);
      addTearDown(container.dispose);

      expect(container.read(agentBackendChoiceProvider), isNull);
      expect(container.read(startupAgentProvider), isNull);
      expect(container.read(activeAgentBackendProvider), isNull);
      expect(container.read(knownAgentsProvider), isEmpty);
      expect(
        AgentBackendChoiceController.resolveInitialChoice(startup: 'codex', lastUsed: 'claude'),
        isNull,
      );

      await container.read(agentBackendChoiceProvider.notifier).select('claude');
      expect(container.read(agentBackendChoiceProvider), isNull);
      expect(container.read(activeAgentBackendProvider), isNull);
    },
    skip: !dshOnlyAgents,
  );

  testWidgets(
    'fork builds show only DSH on the Agents page, engine bar and host sheet',
    (tester) async {
      usePhoneSurface(tester);
      final l10n = lookupL10n(AppLocale.zhCN);

      await tester.pumpWidget(_app(const AgentsPage(), const []));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('agents-dsh-row')), findsOneWidget);
      expect(find.text(l10n.agentBackendDsh), findsOneWidget);
      expect(find.text(l10n.agentBackendDshSubtitle), findsOneWidget);
      expect(find.text(l10n.agentBackendMore), findsNothing);
      expect(find.text(l10n.agentCustomTitle), findsNothing);
      expect(find.byKey(const ValueKey('agents-rescan')), findsNothing);
      expect(find.byKey(const ValueKey('agents-startup')), findsNothing);
      expect(find.text('Claude'), findsNothing);
      expect(find.text('Codex'), findsNothing);

      await tester.pumpWidget(_app(const SingleChildScrollView(child: AgentBackendSection()), const []));
      await tester.pumpAndSettle();
      expect(find.text(l10n.agentBackendDsh), findsOneWidget);
      expect(find.text(l10n.agentBackendDshSubtitle), findsOneWidget);
      expect(find.byKey(const ValueKey('agent-backend-manage-tile')), findsNothing);
      expect(find.byKey(const ValueKey('agent-detect-failed-tile')), findsNothing);
      expect(find.text('Claude'), findsNothing);

      await tester.pumpWidget(_app(AgentEngineBar(onLeave: () {}), const []));
      await tester.pumpAndSettle();
      expect(find.text(l10n.agentBackendDsh), findsOneWidget);
      expect(find.byTooltip(l10n.agentsManage), findsOneWidget);
      expect(find.text('Claude Agent'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    skip: !dshOnlyAgents,
  );
}
