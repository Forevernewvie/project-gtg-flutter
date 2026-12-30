import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:project_gtg/core/logging/app_logger.dart';
import 'package:project_gtg/core/platform/app_build_info.dart';
import 'package:project_gtg/features/update/services/app_update_checker.dart';

class _RecordingLogger implements AppLogger {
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
  _FakeBuildInfoReader(this.versionCode);

  int versionCode;

  @override
  Future<AppBuildInfo> read() async => AppBuildInfo(
    versionName: '1.2.2',
    versionCode: versionCode,
    packageName: 'com.forevernewvie.projectgtg',
  );
}

Future<int> _findFreePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<void> _waitForHealth(Uri healthUri) async {
  final client = HttpClient();
  try {
    for (var attempt = 0; attempt < 40; attempt++) {
      try {
        final req = await client.getUrl(healthUri);
        final res = await req.close();
        await res.drain<void>();
        if (res.statusCode == 200) return;
      } catch (_) {
        // Server still starting.
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw StateError('Update server did not become healthy at $healthUri');
  } finally {
    client.close(force: true);
  }
}

Future<int> _postAdminVersions(
  Uri uri,
  String secret,
  Map<String, Object?> payload,
) async {
  final client = HttpClient();
  try {
    final req = await client.postUrl(uri);
    req.headers.contentType = ContentType.json;
    req.headers.set('X-Admin-Secret', secret);
    req.write(jsonEncode(payload));
    final res = await req.close();
    await res.drain<void>();
    return res.statusCode;
  } finally {
    client.close(force: true);
  }
}

void main() {
  final serverEntry = File('server/gtg-update-server/dist/server.js');
  final canRunNodeE2E = serverEntry.existsSync();

  test(
    'AppUpdateChecker talks over real HTTP to Node gtg-update-server across OPTIONAL, up-to-date, FORCE, and maintenance',
    skip: canRunNodeE2E
        ? false
        : 'server/gtg-update-server/dist/server.js not built',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('gtg-update-e2e-');
      final dataFile = File('${tempDir.path}/versions.json');
      const adminSecret = 'e2e-admin-secret-at-least-32-chars!!';
      final port = await _findFreePort();
      final baseUrl = 'http://127.0.0.1:$port';

      Map<String, Object?> makeVersions({
        required int code,
        required String name,
        required String updateType,
        required bool maintenanceActive,
        String maintenanceMessage = '',
      }) {
        return <String, Object?>{
          'android': <String, Object?>{
            'versionCode': code,
            'versionName': name,
            'updateType': updateType,
            'title': 'PROJECT GTG $name',
            'message': 'Update $name ready',
            'storeUrl':
                'https://play.google.com/store/apps/details?id=com.forevernewvie.projectgtg',
            'maintenance': <String, Object?>{
              'isActive': maintenanceActive,
              'message': maintenanceMessage,
            },
          },
          'ios': <String, Object?>{
            'versionCode': code,
            'versionName': name,
            'updateType': updateType,
            'title': 'PROJECT GTG $name',
            'message': 'Update $name ready',
            'storeUrl': 'https://apps.apple.com',
            'maintenance': <String, Object?>{
              'isActive': maintenanceActive,
              'message': maintenanceMessage,
            },
          },
        };
      }

      await dataFile.writeAsString(
        jsonEncode(
          makeVersions(
            code: 23,
            name: '1.2.3',
            updateType: 'OPTIONAL',
            maintenanceActive: false,
          ),
        ),
      );

      final proc = await Process.start(
        'node',
        <String>[serverEntry.absolute.path],
        environment: <String, String>{
          ...Platform.environment,
          'PORT': '$port',
          'DATA_FILE': dataFile.path,
          'ADMIN_SECRET': adminSecret,
        },
      );

      addTearDown(() async {
        proc.kill(ProcessSignal.sigterm);
        await proc.exitCode.timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            proc.kill(ProcessSignal.sigkill);
            return -1;
          },
        );
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      await _waitForHealth(Uri.parse('$baseUrl/health'));

      final buildInfo = _FakeBuildInfoReader(22);
      final logger = _RecordingLogger();
      final checker = AppUpdateChecker(
        buildInfoReader: buildInfo,
        logger: logger,
        baseUrlOverride: baseUrl,
        skipInDebug: false,
      );

      // 1. OPTIONAL update available (22 < 23)
      final optional = await checker.checkForUpdate();
      expect(optional, isNotNull);
      expect(optional!.updateRequired, isTrue);
      expect(optional.updateType, 'OPTIONAL');
      expect(optional.latestVersionCode, 23);
      expect(optional.maintenanceActive, isFalse);

      // 2. Up to date (23 == 23)
      buildInfo.versionCode = 23;
      final current = await checker.checkForUpdate();
      expect(current, isNotNull);
      expect(current!.updateRequired, isFalse);
      expect(current.updateType, 'NONE');

      // 3. Push FORCE update (24) via authenticated admin endpoint
      final adminUri = Uri.parse('$baseUrl/api/v1/admin/version');
      expect(
        await _postAdminVersions(
          adminUri,
          adminSecret,
          makeVersions(
            code: 24,
            name: '1.2.4',
            updateType: 'FORCE',
            maintenanceActive: false,
          ),
        ),
        200,
      );

      final forced = await checker.checkForUpdate();
      expect(forced, isNotNull);
      expect(forced!.updateRequired, isTrue);
      expect(forced.updateType, 'FORCE');
      expect(forced.latestVersionCode, 24);
      expect(forced.latestVersionName, '1.2.4');

      // 4. Push maintenance mode ON
      expect(
        await _postAdminVersions(
          adminUri,
          adminSecret,
          makeVersions(
            code: 24,
            name: '1.2.4',
            updateType: 'FORCE',
            maintenanceActive: true,
            maintenanceMessage: 'Server maintenance in progress',
          ),
        ),
        200,
      );

      final maint = await checker.checkForUpdate();
      expect(maint, isNotNull);
      expect(maint!.maintenanceActive, isTrue);
      expect(maint.maintenanceMessage, 'Server maintenance in progress');
      expect(maint.updateRequired, isFalse);

      // 5. Push maintenance mode OFF & verify clean recovery
      expect(
        await _postAdminVersions(
          adminUri,
          adminSecret,
          makeVersions(
            code: 23,
            name: '1.2.3',
            updateType: 'OPTIONAL',
            maintenanceActive: false,
          ),
        ),
        200,
      );

      final recovered = await checker.checkForUpdate();
      expect(recovered, isNotNull);
      expect(recovered!.maintenanceActive, isFalse);
      expect(recovered.updateRequired, isFalse);
      expect(logger.warnings, isEmpty);
      expect(logger.errors, isEmpty);
    },
  );
}
