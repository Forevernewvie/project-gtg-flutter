import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watch_connectivity/watch_connectivity.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/logging/logger_provider.dart';
import '../../../core/models/exercise_type.dart';
import '../../coaching/state/gtg_coach_providers.dart';
import '../../workout/state/workout_controller.dart';

typedef WatchLogHandler = Future<void> Function(ExerciseType type, int reps);

class WatchSyncService {
  WatchSyncService({
    required WatchConnectivity watch,
    required AppLogger logger,
    required WatchLogHandler onLogSet,
    required ExerciseType Function() readPrimaryExercise,
    required int Function() readRecommendedReps,
  }) : _watch = watch,
       _logger = logger,
       _onLogSet = onLogSet,
       _readPrimaryExercise = readPrimaryExercise,
       _readRecommendedReps = readRecommendedReps;

  final WatchConnectivity _watch;
  final AppLogger _logger;
  final WatchLogHandler _onLogSet;
  final ExerciseType Function() _readPrimaryExercise;
  final int Function() _readRecommendedReps;
  StreamSubscription<Map<String, dynamic>>? _messageSubscription;

  void initialize() {
    _messageSubscription?.cancel();
    _logger.info(
      'WatchSyncService: Initializing watch connectivity listener...',
    );
    _messageSubscription = _watch.messageStream.listen(
      (message) => unawaited(_onMessageReceived(message)),
      onError: (Object error, StackTrace stackTrace) {
        _logger.warning(
          'WatchSyncService: Watch message stream error',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );
  }

  Future<void> syncRhythmContext(List<bool> last7DaysActive) async {
    try {
      await _watch.updateApplicationContext(<String, dynamic>{
        'rhythm_7d': last7DaysActive,
        'active_days_7d': last7DaysActive.where((d) => d).length,
      });
    } catch (error, stackTrace) {
      _logger.warning(
        'WatchSyncService: Failed to push rhythm context to watch',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void dispose() {
    _messageSubscription?.cancel();
    _messageSubscription = null;
  }

  Future<void> _onMessageReceived(Map<String, dynamic> message) async {
    _logger.info('WatchSyncService: Received message from watch: $message');
    try {
      final action = message['action'];
      if (action != 'log_set') return;

      final rawExerciseKey = message['exercise_key'];
      final exerciseType = rawExerciseKey is String && rawExerciseKey.isNotEmpty
          ? ExerciseType.values.firstWhere(
              (e) => e.key == rawExerciseKey,
              orElse: _readPrimaryExercise,
            )
          : _readPrimaryExercise();

      final rawReps = message['reps'];
      final fallbackReps = _readRecommendedReps();
      final reps = rawReps is num
          ? rawReps.toInt().clamp(1, 200)
          : (fallbackReps > 0 ? fallbackReps : 1);

      await _onLogSet(exerciseType, reps);
      _logger.info(
        'WatchSyncService: Logged 1 set ($reps reps) of $exerciseType from Watch',
      );
    } catch (error, stackTrace) {
      _logger.warning(
        'WatchSyncService: Failed to process watch message',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}

final watchSyncServiceProvider = Provider<WatchSyncService>((ref) {
  final service = WatchSyncService(
    watch: WatchConnectivity(),
    logger: ref.watch(appLoggerProvider),
    onLogSet: (type, reps) =>
        ref.read(workoutControllerProvider.notifier).addLog(type, reps),
    readPrimaryExercise: () =>
        ref.read(userPreferencesValueProvider).primaryExercise,
    readRecommendedReps: () =>
        ref.read(gtgCoachSummaryProvider).recommendedReps,
  );

  ref.onDispose(service.dispose);
  return service;
});
