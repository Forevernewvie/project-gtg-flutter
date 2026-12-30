import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:project_gtg/app/root_overlays.dart';
import 'package:project_gtg/app/root_overlays_policy.dart';
import 'package:project_gtg/core/external_link_launcher.dart';
import 'package:project_gtg/core/logging/app_logger.dart';
import 'package:project_gtg/core/models/exercise_type.dart';
import 'package:project_gtg/core/models/reminder_settings.dart';
import 'package:project_gtg/core/models/user_preferences.dart';
import 'package:project_gtg/core/platform/app_build_info.dart';
import 'package:project_gtg/data/persistence/directory_provider.dart';
import 'package:project_gtg/data/persistence/gtg_persistence.dart';
import 'package:project_gtg/data/persistence/persistence_provider.dart';
import 'package:project_gtg/features/update/models/app_update_info.dart';
import 'package:project_gtg/features/update/services/app_update_checker.dart';
import 'package:project_gtg/l10n/app_localizations.dart';

import 'test_app.dart';

class _DummyDirectoryProvider implements DirectoryProvider {
  @override
  Future<Directory> getApplicationSupportDirectory() async {
    return Directory('/tmp');
  }
}

class _MemoryPersistence extends GtgPersistence {
  _MemoryPersistence()
    : _prefs = const UserPreferences(
        hasCompletedOnboarding: false,
        primaryExercise: ExerciseType.pushUp,
      ),
      super(directoryProvider: _DummyDirectoryProvider());

  UserPreferences _prefs;
  ReminderSettings _settings = ReminderSettings.defaults;

  @override
  Future<UserPreferences> loadUserPreferences() async => _prefs;

  @override
  Future<void> saveUserPreferences(UserPreferences preferences) async {
    _prefs = preferences;
  }

  @override
  Future<ReminderSettings> loadReminderSettings() async => _settings;

  @override
  Future<void> saveReminderSettings(ReminderSettings settings) async {
    _settings = settings;
  }
}

class _FakeExternalLinkLauncher implements ExternalLinkLauncher {
  int launchCount = 0;
  Uri? lastUri;

  @override
  Future<bool> launch(Uri uri) async {
    launchCount += 1;
    lastUri = uri;
    return true;
  }
}

class _FakeAppUpdateChecker extends AppUpdateChecker {
  _FakeAppUpdateChecker(this.update)
    : super(
        buildInfoReader: const _NeverCalledBuildInfoReader(),
        logger: _NoopLogger(),
      );

  final AppUpdateInfo? update;

  @override
  Future<AppUpdateInfo?> checkForUpdate() async => update;
}

class _NeverCalledBuildInfoReader implements AppBuildInfoReader {
  const _NeverCalledBuildInfoReader();

  @override
  Future<AppBuildInfo> read() {
    throw UnimplementedError();
  }
}

class _NoopLogger implements AppLogger {
  @override
  void error(String message, {Object? error, StackTrace? stackTrace}) {}

  @override
  void info(String message) {}

  @override
  void warning(String message, {Object? error, StackTrace? stackTrace}) {}
}

class _SequenceAppUpdateChecker extends AppUpdateChecker {
  _SequenceAppUpdateChecker(this._responses)
    : super(
        buildInfoReader: const _NeverCalledBuildInfoReader(),
        logger: _NoopLogger(),
      );

  final List<AppUpdateInfo?> _responses;
  int callCount = 0;

  @override
  Future<AppUpdateInfo?> checkForUpdate() async {
    final index = callCount < _responses.length
        ? callCount
        : _responses.length - 1;
    callCount += 1;
    return _responses[index];
  }
}

Widget _buildRouterApp({
  required GlobalKey<NavigatorState> navigatorKey,
  required GoRouter router,
}) {
  return MaterialApp.router(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: router,
    builder: (context, child) => RootOverlays(
      navigatorKey: navigatorKey,
      environmentOverride: const RootOverlayEnvironment(
        isTestRuntime: false,
        uiTesting: false,
        smokeScreenshots: false,
      ),
      child: child ?? const SizedBox.shrink(),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'RootOverlays skips first-run onboarding and shows app content immediately',
    (tester) async {
      final persistence = _MemoryPersistence();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [persistenceProvider.overrideWithValue(persistence)],
          child: testApp(
            const RootOverlays(
              environmentOverride: RootOverlayEnvironment(
                isTestRuntime: false,
                uiTesting: false,
                smokeScreenshots: false,
              ),
              child: Scaffold(body: Center(child: Text('base-child'))),
            ),
            locale: const Locale('en'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('base-child'), findsOneWidget);
      expect(persistence._prefs.hasCompletedOnboarding, isFalse);
      expect(persistence._prefs.primaryExercise, ExerciseType.pushUp);
    },
  );

  testWidgets('RootOverlays shows hosted update prompt after splash', (
    tester,
  ) async {
    final persistence = _MemoryPersistence()
      .._prefs = const UserPreferences(
        hasCompletedOnboarding: true,
        primaryExercise: ExerciseType.pushUp,
      );
    final launcher = _FakeExternalLinkLauncher();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          persistenceProvider.overrideWithValue(persistence),
          appUpdateCheckerProvider.overrideWithValue(
            _FakeAppUpdateChecker(
              const AppUpdateInfo(
                updateRequired: true,
                updateType: 'FORCE',
                latestVersionCode: 4,
                latestVersionName: '1.0.0',
                title: 'Update available',
                message: 'A new update is available.',
                storeUrl:
                    'https://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
                maintenanceActive: false,
                maintenanceMessage: '',
              ),
            ),
          ),
          externalLinkLauncherProvider.overrideWithValue(launcher),
        ],
        child: testApp(
          const RootOverlays(
            environmentOverride: RootOverlayEnvironment(
              isTestRuntime: false,
              uiTesting: false,
              smokeScreenshots: false,
            ),
            child: Scaffold(body: Center(child: Text('base-child'))),
          ),
          locale: const Locale('en'),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('A new update is available.'), findsOneWidget);

    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();

    expect(launcher.launchCount, 1);
    expect(launcher.lastUri, isNotNull);
  });

  testWidgets(
    'RootOverlays in MaterialApp.router builder shows FORCE update dialog above routes',
    (tester) async {
      final persistence = _MemoryPersistence()
        .._prefs = const UserPreferences(
          hasCompletedOnboarding: true,
          primaryExercise: ExerciseType.pushUp,
        );
      final launcher = _FakeExternalLinkLauncher();
      final navKey = GlobalKey<NavigatorState>(debugLabel: 'test-root');
      final router = GoRouter(
        navigatorKey: navKey,
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('router-home'))),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            persistenceProvider.overrideWithValue(persistence),
            appUpdateCheckerProvider.overrideWithValue(
              _FakeAppUpdateChecker(
                const AppUpdateInfo(
                  updateRequired: true,
                  updateType: 'FORCE',
                  latestVersionCode: 24,
                  latestVersionName: '1.2.4',
                  title: 'Force Update',
                  message: 'Please upgrade to continue.',
                  storeUrl:
                      'https://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
                  maintenanceActive: false,
                  maintenanceMessage: '',
                ),
              ),
            ),
            externalLinkLauncherProvider.overrideWithValue(launcher),
          ],
          child: _buildRouterApp(navigatorKey: navKey, router: router),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Force Update'), findsOneWidget);
      expect(find.text('Hide for today'), findsNothing);
      expect(find.text('Later'), findsNothing);

      // Tapping outside or back must not dismiss FORCE dialog.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Force Update'), findsOneWidget);

      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(launcher.launchCount, 1);
      expect(
        launcher.lastUri.toString(),
        'https://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
      );
      // FORCE dialog stays visible after launching store URL.
      expect(find.text('Force Update'), findsOneWidget);
    },
  );

  testWidgets(
    'RootOverlays OPTIONAL update snooze persists and suppresses next prompt',
    (tester) async {
      final persistence = _MemoryPersistence()
        .._prefs = const UserPreferences(
          hasCompletedOnboarding: true,
          primaryExercise: ExerciseType.pushUp,
        );
      final checker = _FakeAppUpdateChecker(
        const AppUpdateInfo(
          updateRequired: true,
          updateType: 'OPTIONAL',
          latestVersionCode: 24,
          latestVersionName: '1.2.4',
          title: 'Optional Update',
          message: 'New improvements ready.',
          storeUrl:
              'https://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
          maintenanceActive: false,
          maintenanceMessage: '',
        ),
      );
      final navKey1 = GlobalKey<NavigatorState>(debugLabel: 'test-root-1');
      final router1 = GoRouter(
        navigatorKey: navKey1,
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('home-1'))),
          ),
        ],
      );
      addTearDown(router1.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            persistenceProvider.overrideWithValue(persistence),
            appUpdateCheckerProvider.overrideWithValue(checker),
          ],
          child: _buildRouterApp(navigatorKey: navKey1, router: router1),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Optional Update'), findsOneWidget);
      await tester.tap(find.text('Hide for today'));
      await tester.pumpAndSettle();
      expect(find.text('Optional Update'), findsNothing);

      // Re-mount app: snooze must suppress the optional prompt.
      final navKey2 = GlobalKey<NavigatorState>(debugLabel: 'test-root-2');
      final router2 = GoRouter(
        navigatorKey: navKey2,
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('home-2'))),
          ),
        ],
      );
      addTearDown(router2.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            persistenceProvider.overrideWithValue(persistence),
            appUpdateCheckerProvider.overrideWithValue(checker),
          ],
          child: _buildRouterApp(navigatorKey: navKey2, router: router2),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('home-2'), findsOneWidget);
      expect(find.text('Optional Update'), findsNothing);
    },
  );

  testWidgets(
    'RootOverlays maintenance dialog blocks and Retry re-checks until cleared',
    (tester) async {
      final persistence = _MemoryPersistence()
        .._prefs = const UserPreferences(
          hasCompletedOnboarding: true,
          primaryExercise: ExerciseType.pushUp,
        );
      final checker = _SequenceAppUpdateChecker(<AppUpdateInfo?>[
        const AppUpdateInfo(
          updateRequired: false,
          updateType: 'NONE',
          latestVersionCode: 23,
          latestVersionName: '1.2.3',
          title: '',
          message: '',
          storeUrl: '',
          maintenanceActive: true,
          maintenanceMessage: 'Scheduled server maintenance.',
        ),
        const AppUpdateInfo(
          updateRequired: false,
          updateType: 'NONE',
          latestVersionCode: 23,
          latestVersionName: '1.2.3',
          title: '',
          message: '',
          storeUrl: '',
          maintenanceActive: false,
          maintenanceMessage: '',
        ),
      ]);
      final navKey = GlobalKey<NavigatorState>(debugLabel: 'test-maint');
      final router = GoRouter(
        navigatorKey: navKey,
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('maint-home'))),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            persistenceProvider.overrideWithValue(persistence),
            appUpdateCheckerProvider.overrideWithValue(checker),
          ],
          child: _buildRouterApp(navigatorKey: navKey, router: router),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Maintenance Notice'), findsOneWidget);
      expect(find.text('Scheduled server maintenance.'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(checker.callCount, 2);
      expect(find.text('Maintenance Notice'), findsNothing);
      expect(find.text('maint-home'), findsOneWidget);
    },
  );
}
