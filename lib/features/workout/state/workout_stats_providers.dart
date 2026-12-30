import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock.dart';
import '../../../core/date_utils.dart';
import '../../../core/models/exercise_log.dart';
import '../../../core/models/exercise_type.dart';
import '../services/workout_analytics_service.dart';
import 'workout_controller.dart';

final workoutAnalyticsServiceProvider = Provider<WorkoutAnalyticsService>((
  ref,
) {
  return const WorkoutAnalyticsService();
});

final workoutLogsProvider = Provider<List<ExerciseLog>>((ref) {
  return ref.watch(workoutControllerProvider).asData?.value.logs ??
      const <ExerciseLog>[];
});

final sortedWorkoutLogsProvider = Provider<List<ExerciseLog>>((ref) {
  final sorted = List<ExerciseLog>.of(ref.watch(workoutLogsProvider))
    ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  return UnmodifiableListView<ExerciseLog>(sorted);
});

final todayTotalsProvider = Provider<Map<ExerciseType, int>>((ref) {
  final logs = ref.watch(workoutLogsProvider);
  final service = ref.watch(workoutAnalyticsServiceProvider);
  final now = ref.watch(clockProvider).now();
  return service.totalsForDay(logs, now);
});

final todayTotalSumProvider = Provider<int>((ref) {
  final service = ref.watch(workoutAnalyticsServiceProvider);
  return service.sumTotals(ref.watch(todayTotalsProvider));
});

final activeDaysLast14Provider = Provider<int>((ref) {
  final logs = ref.watch(workoutLogsProvider);
  if (logs.isEmpty) return 0;

  final now = ref.watch(clockProvider).now();
  final start = addCalendarDays(startOfDay(now), -13);
  final days = <int>{};

  for (final log in logs) {
    if (!log.timestamp.isBefore(start) && !log.timestamp.isAfter(now)) {
      days.add(
        DateTime.utc(
          log.timestamp.year,
          log.timestamp.month,
          log.timestamp.day,
        ).millisecondsSinceEpoch,
      );
    }
  }

  return days.length;
});
