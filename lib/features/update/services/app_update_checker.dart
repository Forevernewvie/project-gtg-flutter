import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient, HttpException, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_config.dart';
import '../../../core/app_link_policy.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/logging/logger_provider.dart';
import '../../../core/platform/app_build_info.dart';
import '../models/app_update_info.dart';

typedef JsonLoader = Future<Object?> Function(Uri uri);

/// Compares the current app build to the configured update endpoint.
class AppUpdateChecker {
  const AppUpdateChecker({
    required AppBuildInfoReader buildInfoReader,
    required AppLogger logger,
    JsonLoader? loadJson,
    String? baseUrlOverride,
    bool skipInDebug = kDebugMode,
  }) : _buildInfoReader = buildInfoReader,
       _logger = logger,
       _loadJson = loadJson ?? _defaultLoadJson,
       _baseUrlOverride = baseUrlOverride,
       _skipInDebug = skipInDebug;

  static const String skippedWebLog =
      'Skipping update check: web does not support build metadata.';
  static const String skippedDebugLog = 'Skipping update check in debug mode.';
  static const String skippedUnconfiguredLog =
      'Skipping update check: GTG_API_BASE_URL is not configured.';
  static const String invalidManifestUrlLog =
      'Skipping update check: update URL failed validation.';
  static const String invalidStoreUrlLog =
      'Skipping update check: store URL failed validation.';
  static const String failedFetchLog = 'Hosted update manifest fetch failed.';

  static const Duration _requestTimeout = Duration(seconds: 5);
  static const int _maxResponseBytes = 64 * 1024;

  final AppBuildInfoReader _buildInfoReader;
  final AppLogger _logger;
  final JsonLoader _loadJson;
  final String? _baseUrlOverride;
  final bool _skipInDebug;

  Future<AppUpdateInfo?> checkForUpdate() async {
    if (kIsWeb) {
      _logger.info(skippedWebLog);
      return null;
    }

    if (_skipInDebug) {
      _logger.info(skippedDebugLog);
      return null;
    }

    try {
      final buildInfo = await _buildInfoReader.read();
      final platform = Platform.isIOS ? 'ios' : 'android';
      final uri = ApiConfig.buildUri(
        '/api/v1/check-update',
        baseUrlOverride: _baseUrlOverride,
        queryParameters: <String, String>{
          'platform': platform,
          'versionCode': '${buildInfo.versionCode}',
        },
      );
      if (uri == null) {
        _logger.info(skippedUnconfiguredLog);
        return null;
      }

      final rawManifest = await _loadJson(uri);
      final updateInfo = AppUpdateInfo.fromJson(rawManifest);
      if (updateInfo == null) return null;

      if (updateInfo.updateRequired && !updateInfo.maintenanceActive) {
        final storeUri = AppLinkPolicy.parseExternalHttpsUri(
          updateInfo.storeUrl,
        );
        if (storeUri == null) {
          _logger.warning(invalidStoreUrlLog);
          return null;
        }
      }

      return updateInfo;
    } catch (error, stackTrace) {
      _logger.warning(failedFetchLog, error: error, stackTrace: stackTrace);
      return null;
    }
  }

  static Future<Object?> _defaultLoadJson(Uri uri) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 3);

    try {
      final request = await client.getUrl(uri).timeout(_requestTimeout);
      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Unexpected status code ${response.statusCode}',
          uri: uri,
        );
      }

      final bytes = <int>[];
      await for (final chunk in response.timeout(_requestTimeout)) {
        bytes.addAll(chunk);
        if (bytes.length > _maxResponseBytes) {
          throw const FormatException('Update response exceeded size limit.');
        }
      }
      final body = utf8.decode(bytes);
      return jsonDecode(body);
    } finally {
      client.close(force: true);
    }
  }
}

final appUpdateCheckerProvider = Provider<AppUpdateChecker>((ref) {
  return AppUpdateChecker(
    buildInfoReader: ref.watch(appBuildInfoReaderProvider),
    logger: ref.watch(appLoggerProvider),
  );
});
