import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock.dart';
import '../../../core/date_utils.dart';
import '../../../core/env.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/logging/logger_provider.dart';
import '../../../core/models/exercise_log.dart';
import '../../../core/models/exercise_type.dart';
import '../../../data/persistence/persistence_repositories.dart';
import '../../onboarding/state/user_preferences_controller.dart';
import '../../widget_sync/application/widget_sync_service.dart';
import '../../widget_sync/domain/widget_data_model.dart';

final workoutControllerProvider =
    AsyncNotifierProvider<WorkoutController, WorkoutState>(
      WorkoutController.new,
    );

class WorkoutState {
  const WorkoutState({required this.logs});

  final List<ExerciseLog> logs;
}

class WorkoutController extends AsyncNotifier<WorkoutState> {
  static const int _minReps = 1;
  static const Uuid _uuid = Uuid();
  Future<void> _writeChain = Future<void>.value();

  /// Loads workout logs from persistence.
  @override
  Future<WorkoutState> build() async {
    try {
      final logs = await _repository.loadLogs();
      return WorkoutState(logs: logs);
    } catch (error, stackTrace) {
      _logger.warning(
        'Failed to load workout logs. Falling back to empty history.',
        error: error,
        stackTrace: stackTrace,
      );
      return const WorkoutState(logs: <ExerciseLog>[]);
    }
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final prev = _writeChain;
    final run = prev.then((_) => action());
    _writeChain = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  /// Appends one new log and persists it atomically.
  Future<void> addLog(ExerciseType type, int reps, {DateTime? timestamp}) {
    return _serialize(() async {
      final previous = state;
      final current = previous.asData?.value ?? await future;
      if (!ref.mounted) return;

      final log = _buildLog(type: type, reps: reps, timestamp: timestamp);
      final updated = List<ExerciseLog>.unmodifiable(<ExerciseLog>[
        ...current.logs,
        log,
      ]);
      state = AsyncData(WorkoutState(logs: updated));

      try {
        await _repository.saveLogs(updated);
      } catch (error, stackTrace) {
        if (ref.mounted) {
          state = previous;
        }
        _logger.error(
          'Failed to persist workout logs.',
          error: error,
          stackTrace: stackTrace,
        );
        rethrow;
      }

      if (!ref.mounted || Env.useFakes) return;
      await _syncWidgetSafely(updated, fallbackType: type);
    });
  }

  /// Clears all logs and persists the empty state.
  Future<void> clearAll() {
    return _serialize(() async {
      final previous = state;
      state = const AsyncData(WorkoutState(logs: <ExerciseLog>[]));
      try {
        await _repository.saveLogs(<ExerciseLog>[]);
      } catch (error, stackTrace) {
        if (ref.mounted) {
          state = previous;
        }
        _logger.error(
          'Failed to clear workout logs.',
          error: error,
          stackTrace: stackTrace,
        );
        rethrow;
      }

      if (!ref.mounted || Env.useFakes) return;
      await _syncWidgetSafely(const <ExerciseLog>[]);
    });
  }

  Future<void> _syncWidgetSafely(
    List<ExerciseLog> logs, {
    ExerciseType? fallbackType,
  }) async {
    try {
      final prefs = ref.read(userPreferencesControllerProvider).asData?.value;
      final primaryExercise =
          prefs?.primaryExercise ?? fallbackType ?? ExerciseType.pushUp;
      final targetTotal = prefs == null
          ? 0
          : prefs.primaryExerciseDailySetTarget *
                (prefs.primaryExerciseMaxReps > 0
                    ? (prefs.primaryExerciseMaxReps * 0.5).floor().clamp(
                        1,
                        prefs.primaryExerciseMaxReps,
                      )
                    : 0);
      final now = ref.read(clockProvider).now();
      final todayTotal = logs
          .where(
            (l) => l.type == primaryExercise && isSameDay(l.timestamp, now),
          )
          .fold<int>(0, (sum, l) => sum + l.reps);

      await WidgetSyncService.syncData(
        WidgetDataModel(
          todayTotal: todayTotal,
          targetTotal: targetTotal,
          primaryExercise: primaryExercise,
        ),
      );
    } catch (error, stackTrace) {
      _logger.warning(
        'Failed to sync home widget after workout update.',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Builds a valid immutable log object from UI input.
  ExerciseLog _buildLog({
    required ExerciseType type,
    required int reps,
    DateTime? timestamp,
  }) {
    final now = timestamp ?? ref.read(clockProvider).now();
    final normalizedReps = reps < _minReps ? _minReps : reps;

    return ExerciseLog(
      id: _uuid.v4(),
      type: type,
      reps: normalizedReps,
      timestamp: now,
    );
  }

  /// Exposes the repository abstraction to keep the controller storage-agnostic.
  WorkoutLogRepository get _repository =>
      ref.read(workoutLogRepositoryProvider);

  /// Exposes the injected logger so failures remain observable in tests and runtime.
  AppLogger get _logger => ref.read(appLoggerProvider);
}
