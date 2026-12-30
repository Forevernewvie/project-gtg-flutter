import '../../core/date_utils.dart';
import '../../core/models/exercise_log.dart';
import '../../core/models/user_preferences.dart';
import 'gtg_coach_policy.dart';
import 'gtg_retention_policy.dart';
import 'models/gtg_coach_recommendation.dart';

/// Local rule engine that mirrors the shape of server-generated coach guidance.
final class AdaptiveGtgCoachPolicy {
  const AdaptiveGtgCoachPolicy();

  GtgCoachRecommendation recommend({
    required UserPreferences preferences,
    required List<ExerciseLog> logs,
    required DateTime now,
  }) {
    final summary = GtgCoachPolicy.summarize(
      preferences: preferences,
      logs: logs,
      now: now,
    );
    final recentWindow = buildCoachVolumeWindow(
      logs: logs,
      preferences: preferences,
      now: now,
    );
    final quietDays = countQuietDays(logs, now, preferences);

    final intensity = _intensity(
      recentVolume: recentWindow.recentVolume,
      previousVolume: recentWindow.previousVolume,
      quietDays: quietDays,
      retestDue: summary.retestDue,
    );
    final recommendedSets = _recommendedSets(summary.dailySetTarget, intensity);
    final recommendedReps = summary.recommendedReps > 0
        ? summary.recommendedReps
        : (GtgRetentionPolicy.defaultReps[preferences.primaryExercise] ?? 5);

    return GtgCoachRecommendation(
      exerciseType: preferences.primaryExercise,
      recommendedSets: recommendedSets,
      recommendedRepsPerSet: recommendedReps,
      intensity: intensity,
      message: _message(
        intensity: intensity,
        quietDays: quietDays,
        retestDue: summary.retestDue,
      ),
      reasonCode: _reasonCode(intensity, quietDays, summary.retestDue),
      generatedAt: now,
    );
  }

  /// Computes non-overlapping 7-day calendar windows using half-open intervals
  /// so day `-7` is never dropped and DST transitions never shift boundaries.
  static ({int recentVolume, int previousVolume}) buildCoachVolumeWindow({
    required List<ExerciseLog> logs,
    required UserPreferences preferences,
    required DateTime now,
  }) {
    final todayStart = startOfDay(now);
    final recentStart = addCalendarDays(todayStart, -6);
    final previousStart = addCalendarDays(todayStart, -13);
    final nowExclusive = now.add(const Duration(microseconds: 1));

    var recentVolume = 0;
    var previousVolume = 0;
    for (final log in logs) {
      if (log.type != preferences.primaryExercise) continue;
      if (isInRange(log.timestamp, recentStart, nowExclusive)) {
        recentVolume += log.reps;
      } else if (isInRange(log.timestamp, previousStart, recentStart)) {
        previousVolume += log.reps;
      }
    }
    return (recentVolume: recentVolume, previousVolume: previousVolume);
  }

  static int countQuietDays(
    List<ExerciseLog> logs,
    DateTime now,
    UserPreferences preferences,
  ) {
    final today = startOfDay(now);
    for (var offset = 0; offset < 14; offset++) {
      final day = addCalendarDays(today, -offset);
      final hasLog = logs.any(
        (log) =>
            log.type == preferences.primaryExercise &&
            isSameDay(log.timestamp, day),
      );
      if (hasLog) return offset;
    }
    return 14;
  }

  GtgCoachIntensity _intensity({
    required int recentVolume,
    required int previousVolume,
    required int quietDays,
    required bool retestDue,
  }) {
    if (quietDays >= 3 || retestDue) return GtgCoachIntensity.recover;
    if (previousVolume > 0 && recentVolume <= 0) {
      return GtgCoachIntensity.recover;
    }
    if (previousVolume > 0 && recentVolume >= (previousVolume * 1.25)) {
      return GtgCoachIntensity.maintain;
    }
    if (recentVolume > 0 &&
        previousVolume > 0 &&
        recentVolume < previousVolume) {
      return GtgCoachIntensity.maintain;
    }
    return GtgCoachIntensity.progress;
  }

  int _recommendedSets(int dailySetTarget, GtgCoachIntensity intensity) {
    return switch (intensity) {
      GtgCoachIntensity.recover => (dailySetTarget * 0.5).ceil().clamp(1, 30),
      GtgCoachIntensity.maintain => dailySetTarget.clamp(1, 30),
      GtgCoachIntensity.progress => (dailySetTarget + 1).clamp(1, 30),
    };
  }

  String _message({
    required GtgCoachIntensity intensity,
    required int quietDays,
    required bool retestDue,
  }) {
    if (retestDue) {
      return 'Your max test is stale. Keep today easy and refresh your baseline soon.';
    }
    if (quietDays >= 3) {
      return 'You have been quiet for a few days. Restart with a light GTG day.';
    }
    return switch (intensity) {
      GtgCoachIntensity.recover => 'Keep today easy and rebuild rhythm.',
      GtgCoachIntensity.maintain =>
        'Hold today steady and protect consistency.',
      GtgCoachIntensity.progress =>
        'Your rhythm is stable. Add one easy GTG set today.',
    };
  }

  String _reasonCode(
    GtgCoachIntensity intensity,
    int quietDays,
    bool retestDue,
  ) {
    if (retestDue) return 'retest_due';
    if (quietDays >= 3) return 'restart_after_gap';
    return '${intensity.key}_volume';
  }
}
