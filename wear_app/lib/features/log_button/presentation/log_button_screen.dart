import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/watch_theme.dart';
import '../../../core/wear_os/watch_sync_client.dart';

class LogButtonState extends Notifier<bool> {
  @override
  bool build() => false;
  void setState(bool value) => state = value;
}

final logButtonStateProvider = NotifierProvider<LogButtonState, bool>(
  () => LogButtonState(),
);

class LogErrorState extends Notifier<String?> {
  @override
  String? build() => null;
  void setState(String? value) => state = value;
}

final logErrorProvider = NotifierProvider<LogErrorState, String?>(
  () => LogErrorState(),
);

class LogButtonScreen extends ConsumerStatefulWidget {
  final bool isAmbient;
  const LogButtonScreen({super.key, required this.isAmbient});

  @override
  ConsumerState<LogButtonScreen> createState() => _LogButtonScreenState();
}

class _LogButtonScreenState extends ConsumerState<LogButtonScreen> {
  Timer? _loadingTimer;
  Timer? _errorClearTimer;

  @override
  void dispose() {
    _loadingTimer?.cancel();
    _errorClearTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleLog() async {
    if (widget.isAmbient) return;

    final isLoading = ref.read(logButtonStateProvider);
    if (isLoading) return;

    _loadingTimer?.cancel();
    _errorClearTimer?.cancel();

    HapticFeedback.lightImpact();
    ref.read(logButtonStateProvider.notifier).setState(true);
    ref.read(logErrorProvider.notifier).setState(null);

    try {
      await ref.read(watchSyncClientProvider).sendLogSet();
    } catch (_) {
      if (!mounted) return;
      ref.read(logErrorProvider.notifier).setState('폰 연결 끊김');
      HapticFeedback.vibrate();
      _errorClearTimer = Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        ref.read(logErrorProvider.notifier).setState(null);
      });
    } finally {
      if (mounted) {
        _loadingTimer = Timer(const Duration(milliseconds: 500), () {
          if (!mounted) return;
          ref.read(logButtonStateProvider.notifier).setState(false);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(logButtonStateProvider);
    final errorMsg = ref.watch(logErrorProvider);
    final isAmbient = widget.isAmbient;

    return Scaffold(
      backgroundColor: isAmbient ? Colors.black : WatchTheme.darkBackground,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                button: !isAmbient,
                enabled: !isAmbient && !isLoading,
                label: 'Log 1 GTG set',
                child: GestureDetector(
                  onTap: _handleLog,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: isAmbient ? 160 : (isLoading ? 140 : 160),
                    height: isAmbient ? 160 : (isLoading ? 140 : 160),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isAmbient
                          ? Colors.transparent
                          : WatchTheme.slateGray,
                      border: isAmbient
                          ? Border.all(color: Colors.white54, width: 2)
                          : Border.all(
                              color: isLoading
                                  ? WatchTheme.neonMint
                                  : WatchTheme.border,
                              width: 1.5,
                            ),
                      boxShadow: const [],
                    ),
                    child: Center(
                      child: Text(
                        '+1',
                        style: TextStyle(
                          color: isAmbient
                              ? Colors.white54
                              : WatchTheme.neonMint,
                          fontSize: 64,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (errorMsg != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6.0),
                  child: Text(
                    errorMsg,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
