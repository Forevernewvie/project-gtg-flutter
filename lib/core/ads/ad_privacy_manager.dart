import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';

abstract interface class AdPrivacyClient {
  void requestConsentInfoUpdate(
    ConsentRequestParameters params,
    OnConsentInfoUpdateSuccessListener successListener,
    OnConsentInfoUpdateFailureListener failureListener,
  );

  Future<void> loadAndShowConsentFormIfRequired(
    OnConsentFormDismissedListener onConsentFormDismissedListener,
  );

  Future<bool> canRequestAds();

  Future<PrivacyOptionsRequirementStatus> getPrivacyOptionsRequirementStatus();

  Future<void> showPrivacyOptionsForm(
    OnConsentFormDismissedListener onConsentFormDismissedListener,
  );
}

final class GoogleMobileAdsPrivacyClient implements AdPrivacyClient {
  const GoogleMobileAdsPrivacyClient();

  @override
  void requestConsentInfoUpdate(
    ConsentRequestParameters params,
    OnConsentInfoUpdateSuccessListener successListener,
    OnConsentInfoUpdateFailureListener failureListener,
  ) {
    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      successListener,
      failureListener,
    );
  }

  @override
  Future<void> loadAndShowConsentFormIfRequired(
    OnConsentFormDismissedListener onConsentFormDismissedListener,
  ) {
    return ConsentForm.loadAndShowConsentFormIfRequired(
      onConsentFormDismissedListener,
    );
  }

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<PrivacyOptionsRequirementStatus> getPrivacyOptionsRequirementStatus() {
    return ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
  }

  @override
  Future<void> showPrivacyOptionsForm(
    OnConsentFormDismissedListener onConsentFormDismissedListener,
  ) {
    return ConsentForm.showPrivacyOptionsForm(onConsentFormDismissedListener);
  }
}

class AdPrivacyManager {
  AdPrivacyManager({
    AdPrivacyClient? client,
    Future<InitializationStatus> Function()? initializeMobileAds,
    bool Function()? isAdsEnabled,
  }) : _client = client ?? const GoogleMobileAdsPrivacyClient(),
       _initializeMobileAds =
           initializeMobileAds ?? (() => MobileAds.instance.initialize()),
       _isAdsEnabled = isAdsEnabled ?? (() => AdConfig.isEnabled);

  static final AdPrivacyManager instance = AdPrivacyManager();

  final AdPrivacyClient _client;
  final Future<InitializationStatus> Function() _initializeMobileAds;
  final bool Function() _isAdsEnabled;

  final ValueNotifier<bool> _privacyOptionsRequired = ValueNotifier<bool>(
    false,
  );
  final ValueNotifier<bool> _canRequestAds = ValueNotifier<bool>(false);
  Future<bool>? _prepareFuture;
  Future<void>? _mobileAdsInitFuture;
  bool _mobileAdsInitialized = false;

  ValueListenable<bool> get privacyOptionsRequiredListenable =>
      _privacyOptionsRequired;

  ValueListenable<bool> get canRequestAdsListenable => _canRequestAds;

  bool get isMobileAdsInitialized => _mobileAdsInitialized;

  Future<bool> prepareForAppLaunch() {
    if (!_isAdsEnabled()) {
      _privacyOptionsRequired.value = false;
      _canRequestAds.value = false;
      return Future<bool>.value(false);
    }

    final inFlight = _prepareFuture;
    if (inFlight != null) return inFlight;

    late final Future<bool> future;
    future = _prepareInternal()
        .then((canLoad) {
          // Only cache once initialization fully succeeded so transient
          // offline/consent errors can recover on the next retry.
          if (!canLoad || !_mobileAdsInitialized) {
            if (identical(_prepareFuture, future)) {
              _prepareFuture = null;
            }
          }
          return canLoad;
        })
        .catchError((Object _) {
          if (identical(_prepareFuture, future)) {
            _prepareFuture = null;
          }
          return false;
        });

    _prepareFuture = future;
    return future;
  }

  Future<bool> ensureAdsCanLoad() => prepareForAppLaunch();

  Future<bool> showPrivacyOptionsForm() async {
    if (!_isAdsEnabled()) {
      _privacyOptionsRequired.value = false;
      _canRequestAds.value = false;
      return false;
    }

    final completer = Completer<bool>();
    try {
      await _client.showPrivacyOptionsForm((formError) {
        if (!completer.isCompleted) {
          completer.complete(formError == null);
        }
      });
    } catch (_) {
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    }

    final succeeded = await completer.future;
    await _refreshPrivacyOptionsRequirement();
    try {
      final canRequest = await _client.canRequestAds();
      _canRequestAds.value = canRequest;
      if (!canRequest) {
        _prepareFuture = null;
      }
    } catch (_) {
      // Keep prior consent state if query fails transiently.
    }
    return succeeded;
  }

  Future<bool> _prepareInternal() async {
    final updateSucceeded = await _requestConsentInfoUpdate();
    if (updateSucceeded) {
      await _loadAndShowConsentFormIfRequired();
    }

    await _refreshPrivacyOptionsRequirement();

    final canRequestAds = await _client.canRequestAds();
    _canRequestAds.value = canRequestAds;
    if (canRequestAds) {
      await _ensureMobileAdsInitialized();
    }
    return canRequestAds;
  }

  Future<bool> _requestConsentInfoUpdate() async {
    final completer = Completer<bool>();
    try {
      _client.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          if (!completer.isCompleted) completer.complete(true);
        },
        (_) {
          if (!completer.isCompleted) completer.complete(false);
        },
      );
    } catch (_) {
      if (!completer.isCompleted) completer.complete(false);
    }
    return completer.future;
  }

  Future<void> _loadAndShowConsentFormIfRequired() async {
    final completer = Completer<void>();
    try {
      await _client.loadAndShowConsentFormIfRequired((_) {
        if (!completer.isCompleted) completer.complete();
      });
    } catch (_) {
      if (!completer.isCompleted) completer.complete();
    }
    await completer.future;
  }

  Future<void> _ensureMobileAdsInitialized() {
    final inFlight = _mobileAdsInitFuture;
    if (inFlight != null) return inFlight;

    late final Future<void> future;
    future =
        () async {
          await _initializeMobileAds();
          _mobileAdsInitialized = true;
        }().catchError((Object error, StackTrace stackTrace) {
          if (identical(_mobileAdsInitFuture, future)) {
            _mobileAdsInitFuture = null;
          }
          Error.throwWithStackTrace(error, stackTrace);
        });

    _mobileAdsInitFuture = future;
    return future;
  }

  Future<void> _refreshPrivacyOptionsRequirement() async {
    try {
      final status = await _client.getPrivacyOptionsRequirementStatus();
      _privacyOptionsRequired.value =
          status == PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      _privacyOptionsRequired.value = false;
    }
  }
}
