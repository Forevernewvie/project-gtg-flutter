import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ad_privacy_manager.dart';
import 'ads_service.dart';

class GtgBannerAd extends StatefulWidget {
  const GtgBannerAd({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 14),
    this.includeBottomSafeArea = true,
  });

  final EdgeInsets padding;
  final bool includeBottomSafeArea;

  @override
  State<GtgBannerAd> createState() => _GtgBannerAdState();
}

class _GtgBannerAdState extends State<GtgBannerAd> with WidgetsBindingObserver {
  static const Duration _baseRetryDelay = Duration(seconds: 30);
  static const int _maxRetryAttempts = 5;

  final AdsService _service = AdsService();

  BannerAd? _ad;
  AdSize? _adSize;
  int? _loadedForWidth;
  int? _pendingWidth;
  bool _loading = false;
  bool _loadScheduled = false;
  bool _failed = false;
  bool _isResumed = true;
  int _retryAttempt = 0;
  int _loadGeneration = 0;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AdPrivacyManager.instance.canRequestAdsListenable.addListener(
      _handleConsentChanged,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AdPrivacyManager.instance.canRequestAdsListenable.removeListener(
      _handleConsentChanged,
    );
    _retryTimer?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    _isResumed = resumed;
    if (!resumed) {
      _retryTimer?.cancel();
    } else if (_failed && _loadedForWidth == null) {
      _scheduleRetry();
    }
  }

  void _handleConsentChanged() {
    if (!mounted) return;
    if (!AdPrivacyManager.instance.canRequestAdsListenable.value &&
        _ad != null) {
      _retryTimer?.cancel();
      final stale = _ad;
      setState(() {
        _ad = null;
        _adSize = null;
        _loadedForWidth = null;
        _failed = false;
      });
      stale?.dispose();
    }
  }

  void _scheduleRetry() {
    if (!_isResumed || _retryAttempt >= _maxRetryAttempts) return;

    final multiplier = 1 << _retryAttempt;
    final delay = Duration(
      seconds: (_baseRetryDelay.inSeconds * multiplier).clamp(30, 300),
    );
    _retryAttempt += 1;

    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (!mounted || !_isResumed) return;
      setState(() {
        _loadedForWidth = null;
        _failed = false;
      });
    });
  }

  Future<void> _loadForWidth(int width) async {
    if (!mounted || !AdConfig.isEnabled) return;
    if (_loading) {
      _pendingWidth = width;
      return;
    }
    if (_loadedForWidth == width && _ad != null && _adSize != null) return;

    final generation = ++_loadGeneration;
    _loading = true;
    _failed = false;
    _loadedForWidth = width;
    _pendingWidth = null;
    _retryTimer?.cancel();

    BannerAd? createdAd;
    try {
      final canLoadAds = await _service.ensureInitialized();
      if (!mounted || generation != _loadGeneration) return;
      if (!canLoadAds) {
        setState(() {
          _loading = false;
          _failed = false;
        });
        _scheduleRetry();
        return;
      }

      final anchoredSize =
          await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width);
      if (!mounted || generation != _loadGeneration) return;
      if (anchoredSize == null) {
        setState(() {
          _failed = true;
          _loading = false;
        });
        _scheduleRetry();
        return;
      }

      final previousAd = _ad;
      setState(() {
        _ad = null;
        _adSize = anchoredSize;
      });
      previousAd?.dispose();

      final ad = _service.createBannerAd(
        size: anchoredSize,
        listener: BannerAdListener(
          onAdFailedToLoad: (failedAd, error) {
            failedAd.dispose();
            if (!mounted || generation != _loadGeneration) return;
            setState(() {
              _ad = null;
              _adSize = null;
              _failed = true;
              _loading = false;
            });
            _scheduleRetry();
          },
          onAdLoaded: (loadedAd) {
            if (!mounted || generation != _loadGeneration) {
              loadedAd.dispose();
              return;
            }
            _retryTimer?.cancel();
            _retryAttempt = 0;
            setState(() {
              _ad = loadedAd as BannerAd;
              _failed = false;
              _loading = false;
            });
            _drainPendingWidth();
          },
        ),
      );
      createdAd = ad;
      await ad.load();
    } catch (_) {
      createdAd?.dispose();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _ad = null;
        _adSize = null;
        _failed = true;
        _loading = false;
      });
      _scheduleRetry();
    }
  }

  void _drainPendingWidth() {
    final nextWidth = _pendingWidth;
    if (nextWidth != null && nextWidth != _loadedForWidth) {
      _pendingWidth = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadForWidth(nextWidth);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AdConfig.isEnabled) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite || maxWidth <= 0) {
          return const SizedBox.shrink();
        }

        final mediaPadding = MediaQuery.paddingOf(context);
        final resolvedPadding = widget.padding.resolve(
          Directionality.of(context),
        );
        final leftInset = resolvedPadding.left + mediaPadding.left;
        final rightInset = resolvedPadding.right + mediaPadding.right;
        final availableWidth = (maxWidth - leftInset - rightInset).floor();
        if (availableWidth <= 0) {
          return const SizedBox.shrink();
        }

        if (_loadedForWidth != availableWidth && !_loadScheduled) {
          if (_loading) {
            _pendingWidth = availableWidth;
          } else if (!_failed) {
            _loadScheduled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _loadScheduled = false;
              if (!mounted) return;
              _loadForWidth(availableWidth);
            });
          }
        }

        final currentAd = _ad;
        final currentSize = _adSize;
        if (currentAd == null || currentSize == null || _failed) {
          return const SizedBox.shrink();
        }

        final adWidth = currentSize.width.toDouble();
        final boundedAdWidth = adWidth > availableWidth
            ? availableWidth.toDouble()
            : adWidth;
        final adHeight = currentSize.height.toDouble();
        final safeBottom = widget.includeBottomSafeArea
            ? mediaPadding.bottom
            : 0.0;
        final totalHeight =
            resolvedPadding.top +
            resolvedPadding.bottom +
            safeBottom +
            adHeight;

        return SizedBox(
          height: totalHeight,
          child: Padding(
            padding: EdgeInsets.only(
              left: leftInset,
              top: resolvedPadding.top,
              right: rightInset,
              bottom: resolvedPadding.bottom + safeBottom,
            ),
            child: Align(
              alignment: Alignment.center,
              child: SizedBox(
                width: boundedAdWidth,
                height: adHeight,
                child: AdWidget(key: ObjectKey(currentAd), ad: currentAd),
              ),
            ),
          ),
        );
      },
    );
  }
}
