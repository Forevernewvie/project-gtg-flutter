// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'PROJECT GTG';

  @override
  String get navHome => 'Home';

  @override
  String get navCalendar => 'Rhythm';

  @override
  String get navSettings => 'Settings';

  @override
  String get dashboardTitle => 'COMMAND CENTER';

  @override
  String get dashboardSubtitle =>
      'GREASE THE GROOVE. SUBMAXIMAL REPS. MAXIMUM STRENGTH.';

  @override
  String get dashboardReadyTitle => 'STAY READY';

  @override
  String dashboardPrimarySetHint(String exercise, int count) {
    return 'EXECUTE $exercise: $count REPS. DO IT NOW.';
  }

  @override
  String activeDaysPill(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ACTIVE $count DAYS',
      one: 'ACTIVE 1 DAY',
    );
    return '$_temp0';
  }

  @override
  String get quickLogTitle => 'LOG SET';

  @override
  String get quickLogHelper => 'NO EXCUSES. ADD REPS AND HIT RECORD.';

  @override
  String get decreaseValue => 'Decrease';

  @override
  String get increaseValue => 'Increase';

  @override
  String get reset => 'RESET';

  @override
  String get resetLogsTitle => 'WIPE ALL LOGS?';

  @override
  String get resetLogsMessage =>
      'This will erase your entire history from this device.';

  @override
  String get record => 'LOG IT';

  @override
  String get loadingLogs => 'LOADING ARSENAL...';

  @override
  String get recentLogsTitle => 'RECENT SETS';

  @override
  String get noLogsHint => 'NO SETS TODAY. GET ON THE BAR.';

  @override
  String get noLogsHintHome => 'ZERO REPS. EXECUTE A SET NOW.';

  @override
  String get calendarTitle => 'BATTLE RHYTHM';

  @override
  String get calendarSubtitleHeatmap =>
      'LIGHT IT UP. DARKER CELLS = MORE WORK.';

  @override
  String get today => 'TODAY';

  @override
  String get prevMonthTooltip => 'Previous month';

  @override
  String get nextMonthTooltip => 'Next month';

  @override
  String get monthTotalLabel => 'Month total';

  @override
  String get activeDaysLabel => 'Active days';

  @override
  String dayTotal(int count) {
    return 'Day total $count reps';
  }

  @override
  String get noLogsForDay => 'No logs for this day. Log a set on Home.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsThemeTitle => 'Theme';

  @override
  String get settingsThemeSubtitle =>
      'Choose app appearance. Applied immediately.';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get remindersTitle => 'Reminders';

  @override
  String get remindersSubtitle => 'Set interval, quiet hours, and weekends off';

  @override
  String get settingsCoachTitle => 'GTG Coach';

  @override
  String get settingsCoachSubtitle =>
      'Your max reps, GTG recommendation, and today\'s plan';

  @override
  String get allLogsTitle => 'All Logs';

  @override
  String get allLogsSubtitle => 'Browse by date and exercise';

  @override
  String get aboutTitle => 'About';

  @override
  String get privacyPolicyTitle => 'Privacy Policy';

  @override
  String get privacyPolicySubtitle => 'Ads and data usage';

  @override
  String get adPrivacyChoicesTitle => 'Ad privacy choices';

  @override
  String get adPrivacyChoicesSubtitle => 'Review ad consent options';

  @override
  String get adPrivacyChoicesUnavailable =>
      'Ad privacy choices aren\'t available right now.';

  @override
  String get invalidLink => 'Invalid link.';

  @override
  String get cannotOpenBrowser => 'Couldn\'t open the browser.';

  @override
  String get openExternalFailed => 'Couldn\'t open.';

  @override
  String get appUpdateTitle => 'Update available';

  @override
  String appUpdateBody(String version) {
    return 'A newer version ($version) is available. Update now for the latest improvements.';
  }

  @override
  String get appUpdateLater => 'Later';

  @override
  String get appUpdateNow => 'Update';

  @override
  String get remindersHeadline => 'Quiet and consistent';

  @override
  String get remindersSubheadline =>
      'We only schedule within the time left today.';

  @override
  String get enableRemindersTitle => 'Enable reminders';

  @override
  String get enableRemindersOffSubtitle => 'Turn it on only when you want.';

  @override
  String get enableRemindersNoSlotsSubtitle =>
      'No time slots available. Check quiet hours/weekends off.';

  @override
  String enableRemindersNextScheduledSubtitle(String time, int count) {
    return 'Next $time · $count scheduled';
  }

  @override
  String get scheduleSectionTitle => 'Schedule';

  @override
  String get intervalLabel => 'Interval';

  @override
  String minutesShort(int count) {
    return '$count min';
  }

  @override
  String get maxPerDayLabel => 'Max per day';

  @override
  String get reminderOptimizationTitle => 'Log-based suggestion';

  @override
  String get reminderOptimizationApply => 'Apply';

  @override
  String get reminderOptimizationEnable =>
      'Turn reminders on to rebuild your GTG rhythm.';

  @override
  String reminderOptimizationReduceFrequency(int count) {
    return 'Your recent rhythm is light. Try a $count-minute interval.';
  }

  @override
  String get reminderOptimizationSkipWeekends =>
      'You rarely log on weekends. Try weekends off.';

  @override
  String reminderOptimizationPreferredTime(String time) {
    return 'You often log around $time. Focus reminders near that window.';
  }

  @override
  String get quietHoursTitle => 'Quiet hours';

  @override
  String get startLabel => 'Start';

  @override
  String get endLabel => 'End';

  @override
  String get weekendsOffTitle => 'Weekends off';

  @override
  String get weekendsOffSubtitle => 'No schedules on Sat/Sun';

  @override
  String get silentNotificationsInfo =>
      'Notifications reliably alert you with vibrations and banners.';

  @override
  String get permissionDenied =>
      'Notification permission is required. Enable it in Settings.';

  @override
  String get openSettings => 'Settings';

  @override
  String pickTimeHelp(String label) {
    return 'Select $label time';
  }

  @override
  String tomorrowAt(String time) {
    return 'Tomorrow $time';
  }

  @override
  String get onboardingLater => 'Later';

  @override
  String get onboardingSubtitle =>
      'Not perfect, just frequent. Start in 1 minute.';

  @override
  String get onboardingQuestion => 'Which move will you focus on?';

  @override
  String get onboardingHint => 'Your primary move shows first on Home.';

  @override
  String get onboardingBaselineTitle => 'Optional max reps';

  @override
  String get onboardingBaselineSubtitle =>
      'Add it now or skip it. GTG Coach can use it for a lighter recommendation later.';

  @override
  String get onboardingBaselineFieldLabel => 'Current clean max reps';

  @override
  String get onboardingBaselineFieldHint =>
      'Skip this if you want. You can add it later in GTG Coach.';

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingPushUpSubtitle => 'Fastest routine. Start anywhere.';

  @override
  String get onboardingPullUpSubtitle => 'Pulling strength. Form matters.';

  @override
  String get onboardingDipsSubtitle => 'Push strength. Watch your shoulders.';

  @override
  String get coachFocusTitle => 'Focus move';

  @override
  String get coachFocusSubtitle =>
      'Keep your primary move fresh and repeatable.';

  @override
  String get coachFocusMoveLabel => 'Primary move';

  @override
  String get coachRecommendedRepsLabel => 'Recommended GTG reps';

  @override
  String get coachRecommendedHint =>
      'About half of your max so each set stays well below failure.';

  @override
  String get coachLastTestedLabel => 'Last max test';

  @override
  String get coachLastTestedNever => 'Not yet';

  @override
  String get coachBaselineTitle => 'Baseline';

  @override
  String get coachBaselineSubtitle =>
      'Set your current max and the number of daily practice sets.';

  @override
  String get coachBaselineLabel => 'Current max reps';

  @override
  String get coachDailySetGoalLabel => 'Daily set goal';

  @override
  String get coachPlanTitle => 'Today\'s plan';

  @override
  String get coachPlanSubtitle =>
      'Progress is counted from today\'s logs for your primary move.';

  @override
  String get coachTodayLabel => 'Today';

  @override
  String get coachCompletedSetsLabel => 'Completed sets';

  @override
  String get coachTargetSetsLabel => 'Target sets';

  @override
  String get coachRemainingSetsLabel => 'Remaining sets';

  @override
  String get coachCardReadySubtitle => 'Today\'s GTG suggestion and progress';

  @override
  String get coachCardSetupSubtitle => 'Add max reps for lighter GTG sets';

  @override
  String get coachSetBaselineAction => 'Add max';

  @override
  String get coachAdjustAction => 'Adjust';

  @override
  String get coachSetupHint =>
      'Save your max reps to get lighter GTG sets and track today.';

  @override
  String get coachNotSet => 'Not set';

  @override
  String get coachRetestDueMessage =>
      'It has been over 2 weeks. Recheck your max and refresh the recommendation.';

  @override
  String coachQuickLogRecommended(int count) {
    return 'GTG $count reps';
  }

  @override
  String coachTodayProgress(int done, int target) {
    return '$done/$target sets';
  }

  @override
  String coachRemainingSets(int count) {
    return '$count sets left today';
  }

  @override
  String coachSetsShort(int count) {
    return '$count sets';
  }

  @override
  String get gtgInsightsTitle => 'Local insights';

  @override
  String get gtgInsightsSubtitle => 'Private signals from your recent logs.';

  @override
  String get gtgInsightBaselineMissing =>
      'Add max reps to unlock personalized guidance.';

  @override
  String gtgInsightConsistency(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You trained on $count days in the last 14 days.',
      one: 'You trained on 1 day in the last 14 days.',
    );
    return '$_temp0';
  }

  @override
  String gtgInsightTrainingWindow(String time) {
    return 'Your most common training window is around $time.';
  }

  @override
  String get gtgInsightRetestDue =>
      'Your max test is getting old. Consider a fresh baseline.';

  @override
  String get splashTapToSkip => 'Tap to skip';

  @override
  String get exercisePushUp => 'Push-ups';

  @override
  String get exercisePullUp => 'Pull-ups';

  @override
  String get exerciseDips => 'Dips';

  @override
  String repsWithUnit(int count) {
    return '$count reps';
  }

  @override
  String daysWithUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get notifTitle => 'Time for a set';

  @override
  String get notifBody =>
      'Do one set: push-ups, pull-ups, or dips. Keep your rhythm today.';

  @override
  String get missionTodayTitle => 'Today\'s GTG mission';

  @override
  String get missionTodaySubtitle =>
      'A small plan for coming back today, not a workout marathon.';

  @override
  String get missionRecoveryTitle => 'Return mission';

  @override
  String missionRecoverySubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You missed $count days. One light set is enough to restart.',
      one: 'You missed 1 day. One light set is enough to restart.',
    );
    return '$_temp0';
  }

  @override
  String get missionCompleteTitle => 'Mission complete';

  @override
  String get missionCompleteSubtitle =>
      'Nice rhythm. Extra sets are optional today.';

  @override
  String missionLogAction(int count) {
    return 'Log $count';
  }

  @override
  String get missionProgressLabel => 'Mission progress';

  @override
  String missionProgressValue(int done, int target) {
    return '$done/$target sets';
  }

  @override
  String get missionNextSetLabel => 'Next set';

  @override
  String get missionDoneValue => 'Done';

  @override
  String get missionRhythmLabel => '7-day rhythm';

  @override
  String missionRhythmValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count active days',
      one: '1 active day',
    );
    return '$_temp0';
  }

  @override
  String calendarRhythmMessage(int count7, int count14) {
    return 'You logged on $count7 of the last 7 days ($count14/14). Keep the rhythm light and repeatable.';
  }

  @override
  String calendarRecoveryMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'No penalty for a gap. You missed $count days; restart with one easy set today.',
      one:
          'No penalty for a gap. You missed 1 day; restart with one easy set today.',
    );
    return '$_temp0';
  }

  @override
  String get adaptiveCoachTitle => 'Adaptive Coach';

  @override
  String get adaptiveCoachSubtitle =>
      'Adaptive guidance powered by local rules.';

  @override
  String get adaptiveCoachRemoteSource => 'remote server';

  @override
  String get adaptiveCoachLocalSource => 'local rules';

  @override
  String get adaptiveCoachIntensityRecover => 'Recovery';

  @override
  String get adaptiveCoachIntensityMaintain => 'Maintain';

  @override
  String get adaptiveCoachIntensityProgress => 'Progress';

  @override
  String get adaptiveCoachReasonRetestDue => 'max test is due';

  @override
  String get adaptiveCoachReasonRestartAfterGap => 'recent gap detected';

  @override
  String get adaptiveCoachReasonRecoverVolume => 'recovery volume recommended';

  @override
  String get adaptiveCoachReasonMaintainVolume => 'steady volume recommended';

  @override
  String get adaptiveCoachReasonProgressVolume => 'stable rhythm detected';

  @override
  String adaptiveCoachRecommendationLine(
    String intensity,
    String reason,
    String source,
  ) {
    return '$intensity · $reason · source: $source';
  }

  @override
  String get adaptiveCoachRecommendedSetsLabel => 'Recommended sets';

  @override
  String get appMaintenanceTitle => 'Maintenance Notice';

  @override
  String get appMaintenanceBody => 'The server is currently under maintenance.';

  @override
  String get appMaintenanceRetry => 'Retry';

  @override
  String get appUpdateSnoozeToday => 'Hide for today';
}
