import 'package:flutter_test/flutter_test.dart';

import 'package:project_gtg/core/logging/app_logger.dart';
import 'package:project_gtg/core/platform/app_build_info.dart';
import 'package:project_gtg/features/update/services/app_update_checker.dart';
import 'package:project_gtg/features/update/services/play_in_app_update_client.dart';

class _FakeLogger implements AppLogger {
  final List<String> infos = <String>[];
  final List<String> warnings = <String>[];
  final List<String> errors = <String>[];

  @override
  void error(String message, {Object? error, StackTrace? stackTrace}) {
    errors.add(message);
  }

  @override
  void info(String message) {
    infos.add(message);
  }

  @override
  void warning(String message, {Object? error, StackTrace? stackTrace}) {
    warnings.add(message);
  }
}

class _FakeBuildInfoReader implements AppBuildInfoReader {
  const _FakeBuildInfoReader(this.info);

  final AppBuildInfo info;

  @override
  Future<AppBuildInfo> read() async => info;
}

class _FakePlayUpdateClient implements PlayInAppUpdateClient {
  _FakePlayUpdateClient(this.result);

  final PlayUpdateCheckResult result;
  int checkCalls = 0;

  @override
  Future<PlayUpdateCheckResult> checkForUpdate() async {
    checkCalls += 1;
    return result;
  }

  @override
  Future<bool> completeFlexibleUpdate() async => true;

  @override
  Future<PlayUpdateActionResult> performImmediateUpdate() async =>
      PlayUpdateActionResult.success;

  @override
  Future<PlayUpdateActionResult> startFlexibleUpdate() async =>
      PlayUpdateActionResult.success;
}

void main() {
  const fakeBuildInfo = _FakeBuildInfoReader(
    AppBuildInfo(
      versionName: '1.2.3',
      versionCode: 23,
      packageName: 'com.forevernewvie.projectgtg',
    ),
  );

  Map<String, Object?> sampleHostedManifest({
    int androidCode = 24,
    bool androidForce = false,
    String androidUrl =
        'https://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
    int iosCode = 24,
    String iosUrl = 'https://apps.apple.com/app/id1234567890',
  }) {
    return <String, Object?>{
      'android': <String, Object?>{
        'latestVersionCode': androidCode,
        'latestVersionName': '1.2.4',
        'forceUpdate': androidForce,
        'message': 'Update available.',
        'storeUrl': androidUrl,
      },
      'ios': <String, Object?>{
        'latestVersionCode': iosCode,
        'latestVersionName': '1.2.4',
        'forceUpdate': false,
        'message': 'iOS update available.',
        'storeUrl': iosUrl,
      },
    };
  }

  test(
    'returns update info correctly parsed from custom server when configured',
    () async {
      final checker = AppUpdateChecker(
        buildInfoReader: fakeBuildInfo,
        logger: _FakeLogger(),
        baseUrlOverride: 'https://updates.example.com',
        isIosOverride: false,
        skipInDebug: false,
        loadJson: (uri) async {
          expect(uri.host, 'updates.example.com');
          expect(uri.path, '/api/v1/check-update');
          expect(uri.queryParameters['versionCode'], '23');
          return <String, Object?>{
            'updateRequired': true,
            'updateType': 'FORCE',
            'latestVersion': {'code': 24, 'name': '1.2.4'},
            'title': 'New Update',
            'message': 'Please update',
            'storeUrl':
                'https://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
            'maintenance': {'isActive': false, 'message': ''},
          };
        },
      );

      final update = await checker.checkForUpdate();

      expect(update, isNotNull);
      expect(update!.latestVersionCode, 24);
      expect(update.latestVersionName, '1.2.4');
      expect(update.updateType, 'FORCE');
      expect(update.updateRequired, isTrue);
      expect(update.isPlayManaged, isFalse);
    },
  );

  test(
    'rejects non-HTTPS, third-party APK, and wrong package ID storeUrls',
    () async {
      for (final badUrl in <String>[
        'javascript:alert(1)',
        'http://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
        'https://evil.example.com/project-gtg.apk',
        'https://play.google.com/store/apps/details?id=com.other.app',
      ]) {
        final logger = _FakeLogger();
        final checker = AppUpdateChecker(
          buildInfoReader: fakeBuildInfo,
          logger: logger,
          baseUrlOverride: 'https://updates.example.com',
          isIosOverride: false,
          skipInDebug: false,
          loadJson: (_) async => <String, Object?>{
            'updateRequired': true,
            'updateType': 'FORCE',
            'latestVersion': {'code': 24, 'name': '1.2.4'},
            'storeUrl': badUrl,
            'maintenance': {'isActive': false, 'message': ''},
          },
        );

        expect(await checker.checkForUpdate(), isNull, reason: badUrl);
        expect(
          logger.warnings,
          contains(AppUpdateChecker.invalidStoreUrlLog),
          reason: badUrl,
        );
      }
    },
  );

  test('tolerates malformed nested fields without throwing', () async {
    final checker = AppUpdateChecker(
      buildInfoReader: fakeBuildInfo,
      logger: _FakeLogger(),
      baseUrlOverride: 'https://updates.example.com',
      isIosOverride: false,
      skipInDebug: false,
      loadJson: (_) async => <String, Object?>{
        'updateRequired': false,
        'updateType': 'NONE',
        'latestVersion': '1.2.3',
        'maintenance': false,
      },
    );

    final update = await checker.checkForUpdate();
    expect(update, isNotNull);
    expect(update!.latestVersionCode, 0);
    expect(update.maintenanceActive, isFalse);
  });

  test(
    'Android uses Play In-App Update when available and defaults to OPTIONAL flexible',
    () async {
      final play = _FakePlayUpdateClient(
        const PlayUpdateCheckResult(
          status: PlayUpdateStatus.updateAvailable,
          availableVersionCode: 24,
          flexibleAllowed: true,
          immediateAllowed: true,
          updatePriority: 2,
        ),
      );
      final checker = AppUpdateChecker(
        buildInfoReader: fakeBuildInfo,
        logger: _FakeLogger(),
        playUpdateClient: play,
        isIosOverride: false,
        skipInDebug: false,
        loadJson: (_) async => throw StateError('must not fetch manifest'),
      );

      final update = await checker.checkForUpdate();
      expect(play.checkCalls, 1);
      expect(update, isNotNull);
      expect(update!.isPlayManaged, isTrue);
      expect(update.updateType, 'OPTIONAL');
      expect(update.flexibleAllowed, isTrue);
      expect(update.latestVersionCode, 24);
      expect(update.latestVersionName, 'build 24');
    },
  );

  test(
    'Android promotes critical Play update (priority >= 4) to FORCE immediate',
    () async {
      final play = _FakePlayUpdateClient(
        const PlayUpdateCheckResult(
          status: PlayUpdateStatus.updateAvailable,
          availableVersionCode: 25,
          immediateAllowed: true,
          flexibleAllowed: false,
          updatePriority: 5,
        ),
      );
      final checker = AppUpdateChecker(
        buildInfoReader: fakeBuildInfo,
        logger: _FakeLogger(),
        playUpdateClient: play,
        isIosOverride: false,
        skipInDebug: false,
      );

      final update = await checker.checkForUpdate();
      expect(update, isNotNull);
      expect(update!.isPlayManaged, isTrue);
      expect(update.updateType, 'FORCE');
      expect(update.immediateAllowed, isTrue);
    },
  );

  test(
    'Android returns null when Play explicitly reports updateNotAvailable',
    () async {
      final play = _FakePlayUpdateClient(
        const PlayUpdateCheckResult.notAvailable(),
      );
      final checker = AppUpdateChecker(
        buildInfoReader: fakeBuildInfo,
        logger: _FakeLogger(),
        playUpdateClient: play,
        isIosOverride: false,
        skipInDebug: false,
        loadJson: (_) async => throw StateError('must trust Play Store'),
      );

      expect(await checker.checkForUpdate(), isNull);
      expect(play.checkCalls, 1);
    },
  );

  test(
    'Android falls back to hosted docs/version.json when Play is unavailable',
    () async {
      final play = _FakePlayUpdateClient(
        const PlayUpdateCheckResult.unavailable(),
      );
      final checker = AppUpdateChecker(
        buildInfoReader: fakeBuildInfo,
        logger: _FakeLogger(),
        playUpdateClient: play,
        isIosOverride: false,
        skipInDebug: false,
        loadJson: (uri) async {
          expect(uri.host, 'forevernewvie.github.io');
          expect(uri.path, '/project-gtg-flutter/version.json');
          return sampleHostedManifest(androidCode: 24, androidForce: true);
        },
      );

      final update = await checker.checkForUpdate();
      expect(play.checkCalls, 1);
      expect(update, isNotNull);
      expect(update!.isPlayManaged, isFalse);
      expect(update.updateType, 'FORCE');
      expect(update.latestVersionCode, 24);
      expect(update.latestVersionName, '1.2.4');
    },
  );

  test('hosted manifest returns null when already up to date', () async {
    final checker = AppUpdateChecker(
      buildInfoReader: fakeBuildInfo,
      logger: _FakeLogger(),
      isIosOverride: false,
      skipInDebug: false,
      loadJson: (_) async => sampleHostedManifest(androidCode: 23),
    );

    expect(await checker.checkForUpdate(), isNull);
  });

  test(
    'iOS reads hosted manifest and rejects bare apps.apple.com homepage URL',
    () async {
      final logger = _FakeLogger();
      final badChecker = AppUpdateChecker(
        buildInfoReader: fakeBuildInfo,
        logger: logger,
        isIosOverride: true,
        skipInDebug: false,
        loadJson: (_) async =>
            sampleHostedManifest(iosCode: 24, iosUrl: 'https://apps.apple.com'),
      );
      expect(await badChecker.checkForUpdate(), isNull);
      expect(logger.warnings, contains(AppUpdateChecker.invalidStoreUrlLog));

      final goodChecker = AppUpdateChecker(
        buildInfoReader: fakeBuildInfo,
        logger: _FakeLogger(),
        isIosOverride: true,
        skipInDebug: false,
        loadJson: (_) async => sampleHostedManifest(
          iosCode: 24,
          iosUrl: 'https://apps.apple.com/app/id1234567890',
        ),
      );
      final update = await goodChecker.checkForUpdate();
      expect(update, isNotNull);
      expect(update!.latestVersionName, '1.2.4');
    },
  );

  test('Android surfaces downloaded flexible Play update', () async {
    final play = _FakePlayUpdateClient(
      const PlayUpdateCheckResult(
        status: PlayUpdateStatus.downloaded,
        availableVersionCode: 24,
      ),
    );
    final checker = AppUpdateChecker(
      buildInfoReader: fakeBuildInfo,
      logger: _FakeLogger(),
      playUpdateClient: play,
      isIosOverride: false,
      skipInDebug: false,
    );

    final update = await checker.checkForUpdate();
    expect(update, isNotNull);
    expect(update!.isPlayManaged, isTrue);
    expect(update.isDownloaded, isTrue);
  });
}
