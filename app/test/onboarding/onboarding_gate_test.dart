// First-run gating after the community fork dropped the upstream
// 「官方下载渠道」 notice: a fresh install goes welcome → runtime setup, upgrades
// land straight in the app, and no gating path returns an official-channels
// step even when the stored preference says it was never seen.

import 'package:dsh_app/runtime/runtime_bridge.dart';
import 'package:dsh_app/runtime/runtime_state.dart';
import 'package:dsh_app/state/onboarding_state.dart';
import 'package:dsh_app/state/settings_state.dart';
import 'package:dsh_app/ui/onboarding/appearance_step.dart';
import 'package:dsh_app/ui/onboarding/onboarding_flow.dart';
import 'package:dsh_app/ui/onboarding/onboarding_scaffold.dart';
import 'package:dsh_app/ui/onboarding/runtime_setup_page.dart';
import 'package:dsh_app/ui/onboarding/welcome_page.dart';
import 'package:dsh_app/ui/shell/root_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_optional_support.dart';
import 'parallel_setup_support.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    useSavedHost();
  });

  group('initialOnboardingStep without the official-channels notice', () {
    const fresh = OnboardingPrefs(loaded: true);
    const welcomeOnly = OnboardingPrefs(loaded: true, welcomeSeen: true);
    const seenAll = OnboardingPrefs(loaded: true, welcomeSeen: true, officialChannelsSeen: true);

    test('the onboarding flow has no official-channels step', () {
      expect(OnboardingStep.values.map((s) => s.name), isNot(contains('officialChannels')));
    });

    test('fresh install starts at welcome, then resumes at runtime even when the old flag is unset', () {
      expect(initialOnboardingStep(status: missingStatus, hasApiKey: false, prefs: fresh), OnboardingStep.welcome);
      expect(
        initialOnboardingStep(status: missingStatus, hasApiKey: false, prefs: welcomeOnly),
        OnboardingStep.runtime,
      );
      expect(
        initialOnboardingStep(status: missingStatus, hasApiKey: false, prefs: seenAll),
        OnboardingStep.runtime,
      );
    });

    test('upgrading existing users go straight on (home, runtime upgrade or resumed setup)', () {
      // Local runtime already installed with a key: home.
      expect(initialOnboardingStep(status: stoppedStatus, hasApiKey: true, prefs: welcomeOnly), isNull);
      // Remote / tavern install: home without installing anything.
      expect(
        initialOnboardingStep(
          status: missingStatus,
          hasApiKey: false,
          prefs: welcomeOnly.copyWith(localDeclined: true),
        ),
        isNull,
      );
      // Older rootfs: runtime upgrade.
      const olderRootfs = RuntimeStatus(
        phase: RuntimePhase.notInstalled,
        bundledVersion: bundled,
        installedVersion: 'r4-old',
      );
      expect(initialOnboardingStep(status: olderRootfs, hasApiKey: true, prefs: welcomeOnly), OnboardingStep.runtime);
      // Interrupted first-run setup resumes at its step.
      expect(
        initialOnboardingStep(
          status: missingStatus,
          hasApiKey: false,
          prefs: welcomeOnly.copyWith(setupStep: SetupStep.appearance),
        ),
        OnboardingStep.appearance,
      );
    });

    test('an unpack already underway stays on runtime instead of hiding progress', () {
      expect(
        initialOnboardingStep(status: installingStatus, hasApiKey: false, prefs: welcomeOnly),
        OnboardingStep.runtime,
      );
    });
  });

  test('OnboardingPrefsController still persists the legacy officialChannelsSeen flag', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    container.read(onboardingPrefsProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(container.read(onboardingPrefsProvider).loaded, isTrue);
    expect(container.read(onboardingPrefsProvider).officialChannelsSeen, isFalse);

    await container.read(onboardingPrefsProvider.notifier).markOfficialChannelsSeen();
    expect(container.read(onboardingPrefsProvider).officialChannelsSeen, isTrue);

    final reloaded = ProviderContainer();
    addTearDown(reloaded.dispose);
    reloaded.read(onboardingPrefsProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(reloaded.read(onboardingPrefsProvider).officialChannelsSeen, isTrue);
  });

  group('RootGate transitions without the official-channels notice', () {
    testWidgets('fresh install: welcome -> runtime setup directly', (tester) async {
      final rig = await pumpGate(tester, prefs: const OnboardingPrefs(loaded: true));
      expect(find.byType(WelcomePage), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, '开始'));
      await frames(tester);
      expect(find.byType(RuntimeSetupPage), findsOneWidget);
      expect(rig.prefs.welcomeSeen, isTrue);
      expect(rig.runtime.calls, isEmpty);
    });

    testWidgets('upgrading local user lands home and auto-starts the engine', (tester) async {
      final rig = await pumpGate(
        tester,
        runtime: const LocalRuntimeState(loaded: true, status: stoppedStatus),
        prefs: const OnboardingPrefs(loaded: true, welcomeSeen: true),
        settings: const AppSettings(loaded: true, apiKey: 'sk-test', autoStartLocal: true),
      );
      expect(find.text('home'), findsOneWidget);
      expect(find.byType(OnboardingStepBar), findsNothing);
      expect(rig.runtime.calls, ['start']);
    });

    testWidgets('upgrading remote/tavern user lands home without installing', (tester) async {
      final rig = await pumpGate(
        tester,
        runtime: const LocalRuntimeState(loaded: true, status: missingStatus),
        prefs: const OnboardingPrefs(loaded: true, welcomeSeen: true, localDeclined: true),
      );
      expect(find.text('home'), findsOneWidget);
      expect(rig.runtime.calls, isEmpty);
    });

    testWidgets('upgrading user with older rootfs proceeds to the runtime upgrade', (tester) async {
      const olderRootfs = RuntimeStatus(
        phase: RuntimePhase.notInstalled,
        bundledVersion: bundled,
        installedVersion: 'r4-old',
      );
      final rig = await pumpGate(
        tester,
        runtime: const LocalRuntimeState(loaded: true, status: olderRootfs),
        prefs: const OnboardingPrefs(loaded: true, welcomeSeen: true),
        settings: const AppSettings(loaded: true, apiKey: 'sk-test'),
      );
      expect(find.byType(RuntimeSetupPage), findsOneWidget);
      expect(find.text('DSH 在哪里运行？'), findsNothing);
      expect(rig.runtime.calls, ['install']);
    });

    testWidgets('upgrading mid-parallel-setup resumes setupStep directly', (tester) async {
      final rig = await pumpGate(
        tester,
        runtime: const LocalRuntimeState(loaded: true, status: missingStatus),
        prefs: const OnboardingPrefs(loaded: true, welcomeSeen: true, setupStep: SetupStep.appearance),
      );
      expect(find.byType(AppearanceStepPage), findsOneWidget);
      expect(rig.prefs.setupStep, SetupStep.appearance);
    });
  });
}
