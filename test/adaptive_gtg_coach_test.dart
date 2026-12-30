import 'package:flutter_test/flutter_test.dart';
import 'package:project_gtg/core/models/exercise_log.dart';
import 'package:project_gtg/core/models/exercise_type.dart';
import 'package:project_gtg/core/models/user_preferences.dart';
import 'package:project_gtg/features/coaching/adaptive_gtg_coach.dart';
import 'package:project_gtg/features/coaching/models/gtg_coach_recommendation.dart';

void main() {
  const policy = AdaptiveGtgCoachPolicy();

  test('progresses by one set when recent rhythm is stable', () {
    final now = DateTime(2026, 5, 3, 10);
    final recommendation = policy.recommend(
      preferences: const UserPreferences(
        hasCompletedOnboarding: true,
        primaryExercise: ExerciseType.pushUp,
        primaryExerciseMaxReps: 20,
        primaryExerciseDailySetTarget: 8,
      ),
      logs: <ExerciseLog>[
        _log('a', 10, now.subtract(const Duration(days: 1))),
        _log('b', 10, now.subtract(const Duration(days: 2))),
      ],
      now: now,
    );

    expect(recommendation.intensity, GtgCoachIntensity.progress);
    expect(recommendation.recommendedSets, 9);
    expect(recommendation.recommendedRepsPerSet, 10);
    expect(recommendation.reasonCode, 'progress_volume');
  });

  test('recovers after a long gap', () {
    final now = DateTime(2026, 5, 3, 10);
    final recommendation = policy.recommend(
      preferences: const UserPreferences(
        hasCompletedOnboarding: true,
        primaryExercise: ExerciseType.pushUp,
        primaryExerciseMaxReps: 20,
        primaryExerciseDailySetTarget: 8,
      ),
      logs: <ExerciseLog>[_log('a', 10, now.subtract(const Duration(days: 5)))],
      now: now,
    );

    expect(recommendation.intensity, GtgCoachIntensity.recover);
    expect(recommendation.recommendedSets, 4);
    expect(recommendation.reasonCode, 'restart_after_gap');
  });

  test('includes day -7 logs inside previous 7-day volume window', () {
    final now = DateTime(2026, 5, 10, 12);
    const prefs = UserPreferences(
      hasCompletedOnboarding: true,
      primaryExercise: ExerciseType.pushUp,
      primaryExerciseMaxReps: 20,
      primaryExerciseDailySetTarget: 6,
    );

    final window = AdaptiveGtgCoachPolicy.buildCoachVolumeWindow(
      preferences: prefs,
      now: now,
      logs: <ExerciseLog>[
        _log('prev', 15, DateTime(2026, 5, 3, 18, 30)), // day -7 evening
        _log('recent', 10, DateTime(2026, 5, 4, 0, 0)), // day -6 start
      ],
    );

    expect(window.previousVolume, 15);
    expect(window.recentVolume, 10);
  });

  test('uses unified default reps when baseline is unset', () {
    final now = DateTime(2026, 5, 10, 12);
    final recommendation = policy.recommend(
      preferences: const UserPreferences(
        hasCompletedOnboarding: true,
        primaryExercise: ExerciseType.pushUp,
        primaryExerciseMaxReps: 0,
        primaryExerciseDailySetTarget: 6,
      ),
      logs: const <ExerciseLog>[],
      now: now,
    );

    expect(recommendation.recommendedRepsPerSet, 10);
  });
}

ExerciseLog _log(String id, int reps, DateTime timestamp) {
  return ExerciseLog(
    id: id,
    type: ExerciseType.pushUp,
    reps: reps,
    timestamp: timestamp,
  );
}
