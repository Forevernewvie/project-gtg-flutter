import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_update/in_app_update.dart' as play_update;

import '../../../core/logging/app_logger.dart';
import '../../../core/logging/logger_provider.dart';

enum PlayUpdateStatus {
  unavailable,
  updateNotAvailable,
  updateAvailable,
  downloaded,
}

enum PlayUpdateActionResult { success, userDenied, failed }

final class PlayUpdateCheckResult {
  const PlayUpdateCheckResult({
    required this.status,
    this.availableVersionCode = 0,
    this.immediateAllowed = false,
    this.flexibleAllowed = false,
    this.updatePriority = 0,
    this.inProgress = false,
  });

  const PlayUpdateCheckResult.unavailable()
    : this(status: PlayUpdateStatus.unavailable);

  const PlayUpdateCheckResult.notAvailable()
    : this(status: PlayUpdateStatus.updateNotAvailable);

  final PlayUpdateStatus status;
  final int availableVersionCode;
  final bool immediateAllowed;
  final bool flexibleAllowed;
  final int updatePriority;
  final bool inProgress;
}

abstract interface class PlayInAppUpdateClient {
  Future<PlayUpdateCheckResult> checkForUpdate();
  Future<PlayUpdateActionResult> startFlexibleUpdate();
  Future<PlayUpdateActionResult> performImmediateUpdate();
  Future<bool> completeFlexibleUpdate();
}

/// Wraps Google Play's official In-App Updates API (`com.google.android.play:app-update`).
class DefaultPlayInAppUpdateClient implements PlayInAppUpdateClient {
  const DefaultPlayInAppUpdateClient({required AppLogger logger})
    : _logger = logger;

  final AppLogger _logger;

  @override
  Future<PlayUpdateCheckResult> checkForUpdate() async {
    try {
      final info = await play_update.InAppUpdate.checkForUpdate();

      if (info.installStatus == play_update.InstallStatus.downloaded) {
        return PlayUpdateCheckResult(
          status: PlayUpdateStatus.downloaded,
          availableVersionCode: info.availableVersionCode ?? 0,
          immediateAllowed: info.immediateUpdateAllowed,
          flexibleAllowed: info.flexibleUpdateAllowed,
          updatePriority: info.updatePriority,
        );
      }

      if (info.updateAvailability ==
          play_update.UpdateAvailability.developerTriggeredUpdateInProgress) {
        return PlayUpdateCheckResult(
          status: PlayUpdateStatus.updateAvailable,
          availableVersionCode: info.availableVersionCode ?? 0,
          immediateAllowed: true,
          flexibleAllowed: info.flexibleUpdateAllowed,
          updatePriority: info.updatePriority,
          inProgress: true,
        );
      }

      if (info.updateAvailability ==
          play_update.UpdateAvailability.updateAvailable) {
        return PlayUpdateCheckResult(
          status: PlayUpdateStatus.updateAvailable,
          availableVersionCode: info.availableVersionCode ?? 0,
          immediateAllowed: info.immediateUpdateAllowed,
          flexibleAllowed: info.flexibleUpdateAllowed,
          updatePriority: info.updatePriority,
        );
      }

      return const PlayUpdateCheckResult.notAvailable();
    } catch (error, stackTrace) {
      // Expected on sideloaded/debug APKs or devices without Play Store.
      _logger.warning(
        'Google Play in-app update check unavailable; falling back.',
        error: error,
        stackTrace: stackTrace,
      );
      return const PlayUpdateCheckResult.unavailable();
    }
  }

  @override
  Future<PlayUpdateActionResult> startFlexibleUpdate() async {
    try {
      final result = await play_update.InAppUpdate.startFlexibleUpdate();
      return _mapResult(result);
    } catch (error, stackTrace) {
      _logger.warning(
        'Google Play flexible update failed.',
        error: error,
        stackTrace: stackTrace,
      );
      return PlayUpdateActionResult.failed;
    }
  }

  @override
  Future<PlayUpdateActionResult> performImmediateUpdate() async {
    try {
      final result = await play_update.InAppUpdate.performImmediateUpdate();
      return _mapResult(result);
    } catch (error, stackTrace) {
      _logger.warning(
        'Google Play immediate update failed.',
        error: error,
        stackTrace: stackTrace,
      );
      return PlayUpdateActionResult.failed;
    }
  }

  @override
  Future<bool> completeFlexibleUpdate() async {
    try {
      await play_update.InAppUpdate.completeFlexibleUpdate();
      return true;
    } catch (error, stackTrace) {
      _logger.warning(
        'Failed to complete downloaded Play update.',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  static PlayUpdateActionResult _mapResult(play_update.AppUpdateResult result) {
    return switch (result) {
      play_update.AppUpdateResult.success => PlayUpdateActionResult.success,
      play_update.AppUpdateResult.userDeniedUpdate =>
        PlayUpdateActionResult.userDenied,
      play_update.AppUpdateResult.inAppUpdateFailed =>
        PlayUpdateActionResult.failed,
    };
  }
}

final playInAppUpdateClientProvider = Provider<PlayInAppUpdateClient>((ref) {
  return DefaultPlayInAppUpdateClient(logger: ref.watch(appLoggerProvider));
});
