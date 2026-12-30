import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/logging/logger_provider.dart';
import '../../../core/models/reminder_settings.dart';
import '../../../data/persistence/persistence_repositories.dart';
import '../services/reminder_notification_client.dart';
import '../services/reminder_permission_client.dart';
import 'reminder_dependencies.dart';

final reminderControllerProvider =
    AsyncNotifierProvider<ReminderController, ReminderSettings>(
      ReminderController.new,
    );

class ReminderController extends AsyncNotifier<ReminderSettings> {
  Future<void>? _foregroundSyncFuture;
  Future<void> _operationChain = Future<void>.value();

  /// Loads persisted settings and normalizes schedule state at startup.
  @override
  Future<ReminderSettings> build() async {
    final settings = await _repository.loadReminderSettings();
    if (!settings.enabled) return settings;

    final hasPermission = await _permissionClient.hasPermission();
    if (!hasPermission) {
      return _disableAndClearSchedule(
        settings,
        previousState: AsyncData(settings),
        reason: 'permission-revoked',
      );
    }

    await _reschedule(settings);
    return settings;
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final prev = _operationChain;
    final run = prev.then((_) => action());
    _operationChain = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  /// Re-syncs reminder state when app returns to foreground.
  Future<void> onAppForeground() async {
    final pending = _foregroundSyncFuture;
    if (pending != null) {
      await pending;
      return;
    }

    final future = _serialize(_runForegroundSync);
    _foregroundSyncFuture = future;

    try {
      await future;
    } finally {
      if (identical(_foregroundSyncFuture, future)) {
        _foregroundSyncFuture = null;
      }
    }
  }

  Future<void> _runForegroundSync() async {
    if (!ref.mounted) return;
    final current = state.asData?.value;
    if (current == null || !current.enabled) return;

    final hasPermission = await _permissionClient.hasPermission();
    if (!ref.mounted) return;
    if (!hasPermission) {
      await _disableAndClearSchedule(
        current,
        previousState: state,
        reason: 'permission-revoked',
      );
      return;
    }

    await _reschedule(current);
  }

  /// Toggles reminder scheduling and handles permission workflow.
  Future<bool> setEnabled(bool enabled) {
    return _serialize(() async {
      if (!ref.mounted) return false;
      final previous = state;
      final current = previous.asData?.value ?? ReminderSettings.defaults;

      if (!enabled) {
        await _disableAndClearSchedule(
          current,
          previousState: previous,
          reason: 'user-disabled',
        );
        return true;
      }

      final granted = await _permissionClient.requestPermission();
      if (!ref.mounted) return false;
      if (!granted) {
        await _disableAndClearSchedule(
          current,
          previousState: previous,
          reason: 'permission-denied',
        );
        return false;
      }

      final updated = current.copyWith(enabled: true);
      state = AsyncData(updated);
      try {
        await _persist(updated);
        if (!ref.mounted) return true;
        await _reschedule(updated);
      } catch (_) {
        if (ref.mounted) {
          state = previous;
        }
        rethrow;
      }
      return true;
    });
  }

  /// Persists settings updates and refreshes/cancels schedules accordingly.
  Future<void> updateSettings(ReminderSettings updated) {
    return _serialize(() async {
      if (!ref.mounted) return;
      final previous = state;
      var effective = updated;

      if (effective.enabled) {
        final hasPermission = await _permissionClient.hasPermission();
        if (!ref.mounted) return;
        if (!hasPermission) {
          effective = effective.copyWith(enabled: false);
        }
      }

      state = AsyncData(effective);
      try {
        await _persist(effective);
        if (!ref.mounted) return;
        if (effective.enabled) {
          await _reschedule(effective);
        } else {
          await _notificationClient.cancelAll();
        }
      } catch (_) {
        if (ref.mounted) {
          state = previous;
        }
        rethrow;
      }
    });
  }

  /// Plans and schedules the next batch of reminders.
  Future<void> _reschedule(ReminderSettings settings) async {
    try {
      final planner = ref.read(reminderPlannerProvider);
      final now = ref.read(clockProvider).now();
      final times = planner.planSchedule(now: now, settings: settings);

      final message = await ref.read(reminderMessageProvider).load();
      if (!ref.mounted) return;

      await _notificationClient.scheduleBatch(
        times: times,
        title: message.title,
        body: message.body,
      );
    } catch (error, stackTrace) {
      _logger.error(
        'Failed to schedule reminder notifications.',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Applies a disabled state, persists it, and clears all pending reminders.
  Future<ReminderSettings> _disableAndClearSchedule(
    ReminderSettings current, {
    required AsyncValue<ReminderSettings> previousState,
    required String reason,
  }) async {
    final updated = current.copyWith(enabled: false);
    if (ref.mounted) {
      state = AsyncData(updated);
    }
    try {
      await _persist(updated);
      if (!ref.mounted) return updated;
      await _notificationClient.cancelAll();
      _logger.info('Reminders disabled: $reason');
      return updated;
    } catch (_) {
      if (ref.mounted) {
        state = previousState;
      }
      rethrow;
    }
  }

  /// Persists settings and logs failures to aid debugging.
  Future<void> _persist(ReminderSettings settings) async {
    try {
      await _repository.saveReminderSettings(settings);
    } catch (error, stackTrace) {
      _logger.error(
        'Failed to persist reminder settings.',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  ReminderNotificationClient get _notificationClient =>
      ref.read(reminderNotificationClientProvider);

  ReminderPermissionClient get _permissionClient =>
      ref.read(reminderPermissionClientProvider);

  /// Exposes the repository abstraction to keep the controller storage-agnostic.
  ReminderSettingsRepository get _repository =>
      ref.read(reminderSettingsRepositoryProvider);

  /// Exposes the injected logger so reminder failures remain observable.
  AppLogger get _logger => ref.read(appLoggerProvider);
}
