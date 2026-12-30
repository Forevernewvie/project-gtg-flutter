import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient, HttpException, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_config.dart';
import '../../../core/app_link_policy.dart';
import '../../../core/app_links.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/logging/logger_provider.dart';
import '../../../core/platform/app_build_info.dart';
import '../models/app_update_info.dart';
import 'play_in_app_update_client.dart';

typedef JsonLoader = Future<Object?> Function(Uri uri);

/// Checks for app updates using:
/// 1. Optional custom backend (`--dart-define=GTG_API_BASE_URL=...`).
/// 2. Official Google Play In-App Updates API on Android.
/// 3. Static GitHub Pages manifest (`docs/version.json`) on iOS or Play fallback.
class AppUpdateChecker {
  const AppUpdateChecker({
    required AppBuildInfoReader buildInfoReader,
    required AppLogger logger,
    PlayInAppUpdateClient? playUpdateClient,
    JsonLoader? loadJson,
    String? baseUrlOverride,
    String? manifestUrlOverride,
    bool? isIosOverride,
    bool skipInDebug = kDebugMode,
  }) : _buildInfoReader = buildInfoReader,
       _logger = logger,
       _playUpdateClient = playUpdateClient,
       _loadJson = loadJson ?? _defaultLoadJson,
       _baseUrlOverride = baseUrlOverride,
       _manifestUrlOverride = manifestUrlOverride,
       _isIosOverride = isIosOverride,
       _skipInDebug = skipInDebug;

  static const String androidPackageId = 'com.forevernewvie.projectgtg';
  static const int _criticalPlayUpdatePriority = 4;

  static const String skippedWebLog =
      'Skipping update check: web does not support build metadata.';
  static const String skippedDebugLog = 'Skipping update check in debug mode.';
  static const String invalidManifestUrlLog =
      'Skipping update check: update URL failed validation.';
  static const String invalidStoreUrlLog =
      'Skipping update check: store URL failed validation.';
  static const String failedFetchLog = 'Hosted update manifest fetch failed.';

  static const Duration _requestTimeout = Duration(seconds: 5);
  static const int _maxResponseBytes = 64 * 1024;

  final AppBuildInfoReader _buildInfoReader;
  final AppLogger _logger;
  final PlayInAppUpdateClient? _playUpdateClient;
  final JsonLoader _loadJson;
  final String? _baseUrlOverride;
  final String? _manifestUrlOverride;
  final bool? _isIosOverride;
  final bool _skipInDebug;

  /// Accepts only official Play Store / App Store listing URLs over HTTPS.
  ///
  /// Prevents redirects to third-party APK downloads (Google Play Device and
  /// Network Abuse policy) or generic store homepages.
  static Uri? parseTrustedStoreUri(
    String raw, {
    required bool isIos,
    String expectedPackageId = androidPackageId,
  }) {
    final uri = AppLinkPolicy.parseExternalHttpsUri(raw);
    if (uri == null) return null;

    if (isIos) {
      if (uri.host != 'apps.apple.com') return null;
      if (!uri.path.contains('/app/')) return null;
      return uri;
    }

    if (uri.host != 'play.google.com') return null;
    if (uri.path != '/store/apps/details') return null;
    if (uri.queryParameters['id'] != expectedPackageId) return null;
    return uri;
  }

  Future<AppUpdateInfo?> checkForUpdate() async {
    if (kIsWeb) {
      _logger.info(skippedWebLog);
      return null;
    }

    if (_skipInDebug) {
      _logger.info(skippedDebugLog);
      return null;
    }

    final isIos = _isIosOverride ?? Platform.isIOS;

    try {
      final buildInfo = await _buildInfoReader.read();
      final customBaseUrl = (_baseUrlOverride ?? ApiConfig.baseUrl).trim();

      if (customBaseUrl.isNotEmpty) {
        return await _checkCustomServer(
          buildInfo: buildInfo,
          isIos: isIos,
          customBaseUrl: customBaseUrl,
        );
      }

      if (!isIos && _playUpdateClient != null) {
        final playResult = await _playUpdateClient.checkForUpdate();
        if (playResult.status == PlayUpdateStatus.downloaded) {
          return AppUpdateInfo(
            updateRequired: true,
            updateType: 'OPTIONAL',
            latestVersionCode: playResult.availableVersionCode,
            latestVersionName: playResult.availableVersionCode > 0
                ? 'build ${playResult.availableVersionCode}'
                : 'latest',
            title: '',
            message: '',
            storeUrl: AppLinks.playStoreUrl,
            maintenanceActive: false,
            maintenanceMessage: '',
            isPlayManaged: true,
            isDownloaded: true,
            flexibleAllowed: playResult.flexibleAllowed,
            immediateAllowed: playResult.immediateAllowed,
          );
        }

        if (playResult.status == PlayUpdateStatus.updateAvailable) {
          final forceImmediate =
              playResult.inProgress ||
              (playResult.immediateAllowed &&
                  playResult.updatePriority >= _criticalPlayUpdatePriority);
          return AppUpdateInfo(
            updateRequired: true,
            updateType: forceImmediate ? 'FORCE' : 'OPTIONAL',
            latestVersionCode: playResult.availableVersionCode,
            latestVersionName: playResult.availableVersionCode > 0
                ? 'build ${playResult.availableVersionCode}'
                : 'latest',
            title: '',
            message: '',
            storeUrl: AppLinks.playStoreUrl,
            maintenanceActive: false,
            maintenanceMessage: '',
            isPlayManaged: true,
            flexibleAllowed: playResult.flexibleAllowed,
            immediateAllowed: playResult.immediateAllowed,
          );
        }

        // Trust Play Store when it explicitly reports up-to-date so staged
        // rollouts do not send users to a Play Store page without an Update button.
        if (playResult.status == PlayUpdateStatus.updateNotAvailable) {
          return null;
        }
      }

      return await _checkHostedManifest(buildInfo: buildInfo, isIos: isIos);
    } catch (error, stackTrace) {
      _logger.warning(failedFetchLog, error: error, stackTrace: stackTrace);
      return null;
    }
  }

  Future<AppUpdateInfo?> _checkCustomServer({
    required AppBuildInfo buildInfo,
    required bool isIos,
    required String customBaseUrl,
  }) async {
    final uri = ApiConfig.buildUri(
      '/api/v1/check-update',
      baseUrlOverride: customBaseUrl,
      queryParameters: <String, String>{
        'platform': isIos ? 'ios' : 'android',
        'versionCode': '${buildInfo.versionCode}',
      },
    );
    if (uri == null) {
      _logger.warning(invalidManifestUrlLog);
      return null;
    }

    final rawManifest = await _loadJson(uri);
    final updateInfo = AppUpdateInfo.fromJson(rawManifest);
    if (updateInfo == null) return null;

    if (updateInfo.updateRequired && !updateInfo.maintenanceActive) {
      final storeUri = parseTrustedStoreUri(
        updateInfo.storeUrl,
        isIos: isIos,
        expectedPackageId: buildInfo.packageName.isEmpty
            ? androidPackageId
            : buildInfo.packageName,
      );
      if (storeUri == null) {
        _logger.warning(invalidStoreUrlLog);
        return null;
      }
    }

    return updateInfo;
  }

  Future<AppUpdateInfo?> _checkHostedManifest({
    required AppBuildInfo buildInfo,
    required bool isIos,
  }) async {
    final manifestUrl = (_manifestUrlOverride ?? AppLinks.versionManifestUrl)
        .trim();
    final manifestUri = AppLinkPolicy.parseExternalHttpsUri(manifestUrl);
    if (manifestUri == null) {
      _logger.warning(invalidManifestUrlLog);
      return null;
    }

    final rawManifest = await _loadJson(manifestUri);
    final updateInfo = AppUpdateInfo.fromHostedManifestJson(
      rawManifest,
      isIos: isIos,
      currentVersionCode: buildInfo.versionCode,
    );
    if (updateInfo == null) return null;

    final storeUri = parseTrustedStoreUri(
      updateInfo.storeUrl,
      isIos: isIos,
      expectedPackageId: buildInfo.packageName.isEmpty
          ? androidPackageId
          : buildInfo.packageName,
    );
    if (storeUri == null) {
      _logger.warning(invalidStoreUrlLog);
      return null;
    }

    return updateInfo;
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
    playUpdateClient: ref.watch(playInAppUpdateClientProvider),
  );
});
