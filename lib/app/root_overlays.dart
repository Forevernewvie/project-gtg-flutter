import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/env.dart';
import '../core/external_link_launcher.dart';
import '../core/gtg_gradients.dart';
import '../core/logging/logger_provider.dart';
import '../l10n/app_localizations.dart';
import '../features/onboarding/state/user_preferences_controller.dart';
import '../features/reminders/state/reminder_controller.dart';
import '../features/update/models/app_update_info.dart';
import '../features/update/services/app_update_checker.dart';
import '../features/update/services/play_in_app_update_client.dart';
import '../features/workout/state/workout_controller.dart';
import 'root_overlays_policy.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RootOverlays extends ConsumerStatefulWidget {
  const RootOverlays({
    super.key,
    required this.child,
    this.navigatorKey,
    this.environmentOverride,
  });

  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;
  final RootOverlayEnvironment? environmentOverride;

  @override
  ConsumerState<RootOverlays> createState() => _RootOverlaysState();
}

class _RootOverlaysState extends ConsumerState<RootOverlays>
    with WidgetsBindingObserver {
  static const String _snoozeKey = 'update_snooze_until';
  Timer? _timer;
  bool _showSplash = true;
  bool _overlayChecksActivated = false;
  bool _updateCheckScheduled = false;
  bool _updatePromptShown = false;

  /// Captures environment flags once so UI and lifecycle checks stay consistent.
  RootOverlayEnvironment get _environment =>
      widget.environmentOverride ??
      RootOverlayEnvironment(
        isTestRuntime: Env.isTestRuntime,
        uiTesting: Env.uiTesting,
        smokeScreenshots: Env.smokeScreenshots,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final allowSplash = RootOverlaysPolicy.shouldShowSplash(_environment);
    if (!allowSplash) {
      _showSplash = false;
    } else {
      _timer = Timer(RootOverlaysPolicy.splashDuration, () {
        if (!mounted) return;
        setState(() => _showSplash = false);
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _overlayChecksActivated = true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!RootOverlaysPolicy.shouldSyncRemindersOnLifecycle(
      environment: _environment,
      state: state,
    )) {
      return;
    }

    // Reload logs in case a background widget tap inserted new rows, then sync reminders.
    ref.invalidate(workoutControllerProvider);
    unawaited(ref.read(reminderControllerProvider.notifier).onAppForeground());
  }

  void _skipSplash() {
    if (!_showSplash) return;
    _timer?.cancel();
    setState(() => _showSplash = false);
  }

  @override
  Widget build(BuildContext context) {
    final prefsAsync = !_overlayChecksActivated || _showSplash
        ? null
        : ref.watch(userPreferencesControllerProvider);
    final prefsReady = prefsAsync?.hasValue ?? false;
    if (!_showSplash && prefsReady) {
      _scheduleUpdateCheck();
    }

    return Stack(
      children: <Widget>[
        widget.child,
        if (_showSplash) ...<Widget>[_InAppSplash(onTap: _skipSplash)],
      ],
    );
  }

  void _scheduleUpdateCheck() {
    if (_updateCheckScheduled || _updatePromptShown) return;
    if (_environment.isTestRuntime || _environment.uiTesting) return;

    _updateCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkAndShowUpdate();
    });
  }

  Future<void> _checkAndShowUpdate() async {
    if (!mounted) return;

    final update = await ref.read(appUpdateCheckerProvider).checkForUpdate();
    if (!mounted || update == null || _updatePromptShown) return;

    if (update.updateType == 'OPTIONAL' &&
        !update.maintenanceActive &&
        !update.isDownloaded) {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!mounted) return;
        final snoozeUntil = prefs.getInt(_snoozeKey) ?? 0;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now < snoozeUntil) return;
      } catch (error, stackTrace) {
        ref
            .read(appLoggerProvider)
            .warning(
              'Failed to read update snooze preference.',
              error: error,
              stackTrace: stackTrace,
            );
      }
    }

    if (!mounted || _updatePromptShown) return;
    _updatePromptShown = true;
    await _showUpdatePrompt(update);
  }

  Future<void> _showUpdatePrompt(AppUpdateInfo update) async {
    if (!mounted) return;

    // MaterialApp.router's builder sits above the Navigator; use navigatorKey.
    final dialogContext = widget.navigatorKey?.currentContext ?? context;
    if (!dialogContext.mounted || Navigator.maybeOf(dialogContext) == null) {
      _updatePromptShown = false;
      return;
    }

    final l10n = AppLocalizations.of(dialogContext)!;

    if (update.maintenanceActive) {
      await showDialog<void>(
        context: dialogContext,
        barrierDismissible: false,
        builder: (overlayContext) => PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text(l10n.appMaintenanceTitle),
            content: Text(
              update.maintenanceMessage.isEmpty
                  ? l10n.appMaintenanceBody
                  : update.maintenanceMessage,
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () {
                  Navigator.of(overlayContext).pop();
                  _updatePromptShown = false;
                  unawaited(_checkAndShowUpdate());
                },
                child: Text(l10n.appMaintenanceRetry),
              ),
            ],
          ),
        ),
      );
      return;
    }

    if (!update.updateRequired) return;

    final isForce = update.updateType == 'FORCE';

    await showDialog<void>(
      context: dialogContext,
      barrierDismissible: !isForce,
      builder: (overlayContext) {
        return PopScope(
          canPop: !isForce,
          child: AlertDialog(
            title: Text(
              update.title.isEmpty ? l10n.appUpdateTitle : update.title,
            ),
            content: Text(
              update.message.isEmpty
                  ? l10n.appUpdateBody(update.latestVersionName)
                  : update.message,
            ),
            actions: <Widget>[
              if (!isForce) ...[
                TextButton(
                  onPressed: () async {
                    try {
                      final prefs = await SharedPreferences.getInstance();
                      final snoozeTime = DateTime.now()
                          .add(const Duration(hours: 24))
                          .millisecondsSinceEpoch;
                      await prefs.setInt(_snoozeKey, snoozeTime);
                    } catch (error, stackTrace) {
                      ref
                          .read(appLoggerProvider)
                          .warning(
                            'Failed to save update snooze preference.',
                            error: error,
                            stackTrace: stackTrace,
                          );
                    }
                    if (overlayContext.mounted) {
                      Navigator.of(overlayContext).pop();
                    }
                  },
                  child: Text(l10n.appUpdateSnoozeToday),
                ),
                TextButton(
                  onPressed: () => Navigator.of(overlayContext).pop(),
                  child: Text(l10n.appUpdateLater),
                ),
              ],
              FilledButton(
                onPressed: () async {
                  if (update.isPlayManaged) {
                    await _handlePlayManagedUpdate(
                      overlayContext: overlayContext,
                      update: update,
                      isForce: isForce,
                    );
                    return;
                  }

                  final isIos = !kIsWeb && Platform.isIOS;
                  final uri = AppUpdateChecker.parseTrustedStoreUri(
                    update.storeUrl,
                    isIos: isIos,
                  );
                  if (uri != null) {
                    try {
                      await ref.read(externalLinkLauncherProvider).launch(uri);
                    } catch (error, stackTrace) {
                      ref
                          .read(appLoggerProvider)
                          .warning(
                            'Failed to launch update store URL.',
                            error: error,
                            stackTrace: stackTrace,
                          );
                    }
                  }
                  if (!overlayContext.mounted || isForce) return;
                  Navigator.of(overlayContext).pop();
                },
                child: Text(l10n.appUpdateNow),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handlePlayManagedUpdate({
    required BuildContext overlayContext,
    required AppUpdateInfo update,
    required bool isForce,
  }) async {
    final playClient = ref.read(playInAppUpdateClientProvider);

    if (update.isDownloaded) {
      if (overlayContext.mounted && !isForce) {
        Navigator.of(overlayContext).pop();
      }
      final completed = await playClient.completeFlexibleUpdate();
      if (!completed) {
        await _launchTrustedPlayStore(update.storeUrl);
      }
      return;
    }

    if (!isForce && update.flexibleAllowed) {
      if (overlayContext.mounted) {
        Navigator.of(overlayContext).pop();
      }
      final result = await playClient.startFlexibleUpdate();
      if (result == PlayUpdateActionResult.success) {
        await playClient.completeFlexibleUpdate();
      } else if (result == PlayUpdateActionResult.failed) {
        await _launchTrustedPlayStore(update.storeUrl);
      }
      return;
    }

    if (update.immediateAllowed) {
      final result = await playClient.performImmediateUpdate();
      if (result == PlayUpdateActionResult.failed) {
        await _launchTrustedPlayStore(update.storeUrl);
      }
      if (overlayContext.mounted &&
          !isForce &&
          result != PlayUpdateActionResult.failed) {
        Navigator.of(overlayContext).pop();
      }
      return;
    }

    await _launchTrustedPlayStore(update.storeUrl);
    if (overlayContext.mounted && !isForce) {
      Navigator.of(overlayContext).pop();
    }
  }

  Future<void> _launchTrustedPlayStore(String rawUrl) async {
    final uri = AppUpdateChecker.parseTrustedStoreUri(rawUrl, isIos: false);
    if (uri == null) return;
    try {
      await ref.read(externalLinkLauncherProvider).launch(uri);
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning(
            'Failed to launch Play Store update URL.',
            error: error,
            stackTrace: stackTrace,
          );
    }
  }
}

class _InAppSplash extends StatelessWidget {
  const _InAppSplash({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: GtgGradients.hero(Theme.of(context).brightness),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'GTG',
                    style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'PUSH  ·  PULL  ·  DIPS',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    l10n.splashTapToSkip,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
