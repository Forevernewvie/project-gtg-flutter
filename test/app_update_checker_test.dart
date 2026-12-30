import 'package:flutter_test/flutter_test.dart';

import 'package:project_gtg/core/logging/app_logger.dart';
import 'package:project_gtg/core/platform/app_build_info.dart';
import 'package:project_gtg/features/update/services/app_update_checker.dart';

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

void main() {
  const fakeBuildInfo = _FakeBuildInfoReader(
    AppBuildInfo(
      versionName: '1.0.0',
      versionCode: 3,
      packageName: 'com.forevernewvie.projectgtg',
    ),
  );

  test('returns update info correctly parsed when configured', () async {
    final checker = AppUpdateChecker(
      buildInfoReader: fakeBuildInfo,
      logger: _FakeLogger(),
      baseUrlOverride: 'https://updates.example.com',
      skipInDebug: false,
      loadJson: (uri) async {
        expect(uri.host, 'updates.example.com');
        expect(uri.path, '/api/v1/check-update');
        expect(uri.queryParameters['versionCode'], '3');
        return <String, Object?>{
          'updateRequired': true,
          'updateType': 'FORCE',
          'latestVersion': {'code': 4, 'name': '1.0.1'},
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
    expect(update!.latestVersionCode, 4);
    expect(update.latestVersionName, '1.0.1');
    expect(update.updateType, 'FORCE');
    expect(update.updateRequired, isTrue);
  });

  test('skips update check when base URL is not configured', () async {
    final logger = _FakeLogger();
    final checker = AppUpdateChecker(
      buildInfoReader: fakeBuildInfo,
      logger: logger,
      baseUrlOverride: '',
      skipInDebug: false,
      loadJson: (_) async => throw StateError('must not fetch'),
    );

    expect(await checker.checkForUpdate(), isNull);
    expect(logger.infos, contains(AppUpdateChecker.skippedUnconfiguredLog));
  });

  test('rejects non-HTTPS storeUrl in update response', () async {
    final logger = _FakeLogger();
    final checker = AppUpdateChecker(
      buildInfoReader: fakeBuildInfo,
      logger: logger,
      baseUrlOverride: 'https://updates.example.com',
      skipInDebug: false,
      loadJson: (_) async => <String, Object?>{
        'updateRequired': true,
        'updateType': 'FORCE',
        'latestVersion': {'code': 4, 'name': '1.0.1'},
        'storeUrl': 'javascript:alert(1)',
        'maintenance': {'isActive': false, 'message': ''},
      },
    );

    expect(await checker.checkForUpdate(), isNull);
    expect(logger.warnings, contains(AppUpdateChecker.invalidStoreUrlLog));
  });

  test('tolerates malformed nested fields without throwing', () async {
    final checker = AppUpdateChecker(
      buildInfoReader: fakeBuildInfo,
      logger: _FakeLogger(),
      baseUrlOverride: 'https://updates.example.com',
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
}
