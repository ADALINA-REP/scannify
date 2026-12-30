import 'dart:async';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/logging/app_logger.dart';
import '../../../../core/monetization/admob_config.dart';
import '../../../../core/monetization/admob_initializer.dart';
import '../../domain/services/ad_service.dart';

/// Production Google Mobile Ads implementation supporting Rewarded Video (Scan
/// & Export), frequency-capped Interstitials, and App Open Ads on Android & iOS.
class MobileAdService implements AdService, FullScreenAdCoordinator {
  MobileAdService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const Uuid _uuid = Uuid();
  static const Duration _interstitialCooldown = Duration(seconds: 75);
  static const Duration _appOpenCooldown = Duration(minutes: 30);
  static const Duration _maxAppOpenCacheAge = Duration(hours: 4);

  final DateTime Function() _clock;

  final Map<RewardedPlacement, RewardedAd> _cachedRewardedAds =
      <RewardedPlacement, RewardedAd>{};
  final Set<RewardedPlacement> _loadingPlacements = <RewardedPlacement>{};
  bool _isShowingFullScreenAd = false;

  InterstitialAd? _interstitialAd;
  bool _isLoadingInterstitial = false;
  DateTime? _lastInterstitialShownAt;
  int _savedReceiptsThisSession = 0;

  AppOpenAd? _appOpenAd;
  bool _isLoadingAppOpen = false;
  DateTime? _appOpenLoadedAt;
  DateTime? _lastAppOpenShownAt;
  bool _hasCompletedInitialResume = false;

  @override
  bool get isSupportedPlatform => AdMobConfig.isAdMobSupportedPlatform;

  AdRequest _buildAdRequest() => AdRequest(
    nonPersonalizedAds: !AdMobInitializer.isTrackingAuthorized,
  );

  String? _unitIdForPlacement(RewardedPlacement placement) {
    return switch (placement) {
      RewardedPlacement.extraScan => AdMobConfig.scanRewardedAdUnitId,
      RewardedPlacement.exportDocument => AdMobConfig.exportRewardedAdUnitId,
    };
  }

  // ---------------------------------------------------------------------------
  // 1. Rewarded Video Ads (Extra Scan & CSV/PDF Export Unlock)
  // ---------------------------------------------------------------------------

  @override
  Future<void> preloadRewardedAd(RewardedPlacement placement) async {
    if (!isSupportedPlatform || !AdMobInitializer.isInitialized) return;
    if (_cachedRewardedAds.containsKey(placement) ||
        _loadingPlacements.contains(placement)) {
      return;
    }

    final adUnitId = _unitIdForPlacement(placement);
    if (adUnitId == null) return;

    _loadingPlacements.add(placement);
    try {
      await RewardedAd.load(
        adUnitId: adUnitId,
        request: _buildAdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (RewardedAd ad) {
            _loadingPlacements.remove(placement);
            _cachedRewardedAds[placement]?.dispose();
            _cachedRewardedAds[placement] = ad;
          },
          onAdFailedToLoad: (LoadAdError error) {
            _loadingPlacements.remove(placement);
            AppLogger.warning(
              'MobileAdService',
              'Failed to preload rewarded ad ($placement): ${error.message}',
            );
          },
        ),
      );
    } catch (e) {
      _loadingPlacements.remove(placement);
      AppLogger.warning('MobileAdService', 'Rewarded preload error: $e');
    }
  }

  Future<RewardedAd?> _loadRewardedAdNow(RewardedPlacement placement) async {
    final existing = _cachedRewardedAds.remove(placement);
    if (existing != null) return existing;

    final adUnitId = _unitIdForPlacement(placement);
    if (adUnitId == null || !AdMobInitializer.isInitialized) return null;

    final completer = Completer<RewardedAd?>();
    _loadingPlacements.add(placement);

    try {
      await RewardedAd.load(
        adUnitId: adUnitId,
        request: _buildAdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (RewardedAd ad) {
            _loadingPlacements.remove(placement);
            if (!completer.isCompleted) {
              completer.complete(ad);
            } else {
              ad.dispose();
            }
          },
          onAdFailedToLoad: (LoadAdError error) {
            _loadingPlacements.remove(placement);
            AppLogger.warning(
              'MobileAdService',
              'Rewarded ad failed to load ($placement): ${error.message}',
            );
            if (!completer.isCompleted) {
              completer.complete(null);
            }
          },
        ),
      );
    } catch (_) {
      _loadingPlacements.remove(placement);
      if (!completer.isCompleted) completer.complete(null);
    }

    return completer.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () => null,
    );
  }

  @override
  Future<AdRewardResult> showRewardedAd(RewardedPlacement placement) async {
    if (!isSupportedPlatform || !AdMobInitializer.isInitialized) {
      return AdRewardResult(
        outcome: AdRewardOutcome.notRequiredOnPlatform,
        placement: placement,
      );
    }

    if (_isShowingFullScreenAd) {
      return AdRewardResult(
        outcome: AdRewardOutcome.requestAlreadyInProgress,
        placement: placement,
        userMessage: 'Another advertisement is currently active.',
      );
    }

    _isShowingFullScreenAd = true;
    try {
      final ad = await _loadRewardedAdNow(placement);
      if (ad == null) {
        return AdRewardResult(
          outcome: AdRewardOutcome.adUnavailable,
          placement: placement,
          userMessage:
              'Video ad is unavailable right now. Please check your connection and try again.',
        );
      }

      final completer = Completer<AdRewardResult>();
      bool rewardEarned = false;
      String? rewardType;
      int? rewardAmount;
      String? rewardEventId;

      ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
        onAdShowedFullScreenContent: (_) {
          AdLifecycleGuard.suppressNextAppOpen();
          AdLifecycleGuard.recordFullScreenAdShown();
        },
        onAdDismissedFullScreenContent: (RewardedAd dismissedAd) {
          dismissedAd.dispose();
          AdLifecycleGuard.markReturnedFromSystemSheet();
          AdLifecycleGuard.recordFullScreenAdShown();
          unawaited(preloadRewardedAd(placement));

          if (!completer.isCompleted) {
            if (rewardEarned) {
              completer.complete(
                AdRewardResult(
                  outcome: AdRewardOutcome.rewardEarned,
                  placement: placement,
                  rewardEventId: rewardEventId,
                  rewardType: rewardType,
                  rewardAmount: rewardAmount,
                ),
              );
            } else {
              completer.complete(
                AdRewardResult(
                  outcome: AdRewardOutcome.dismissedWithoutReward,
                  placement: placement,
                  userMessage:
                      'Please watch the full video to unlock this reward.',
                ),
              );
            }
          }
        },
        onAdFailedToShowFullScreenContent: (RewardedAd failedAd, AdError err) {
          failedAd.dispose();
          AdLifecycleGuard.markReturnedFromSystemSheet();
          unawaited(preloadRewardedAd(placement));

          if (!completer.isCompleted) {
            completer.complete(
              AdRewardResult(
                outcome: AdRewardOutcome.adUnavailable,
                placement: placement,
                userMessage: 'Could not display video ad (${err.message}).',
              ),
            );
          }
        },
      );

      await ad.show(
        onUserEarnedReward: (AdWithoutView _, RewardItem reward) {
          rewardEarned = true;
          rewardType = reward.type;
          rewardAmount = reward.amount.toInt();
          rewardEventId = _uuid.v4();
        },
      );

      return await completer.future;
    } catch (e, stackTrace) {
      AppLogger.error(
        'MobileAdService',
        'Error showing rewarded ad.',
        e,
        stackTrace,
      );
      return AdRewardResult(
        outcome: AdRewardOutcome.adUnavailable,
        placement: placement,
        userMessage: 'Unable to show video ad right now. Please try again.',
      );
    } finally {
      _isShowingFullScreenAd = false;
    }
  }

  // ---------------------------------------------------------------------------
  // 2. Interstitial & App Open Full-Screen Ad Coordination
  // ---------------------------------------------------------------------------

  @override
  Future<void> warmupFullScreenAds() async {
    if (!isSupportedPlatform || !AdMobInitializer.isInitialized) return;
    await Future.wait(<Future<void>>[
      _preloadInterstitial(),
      _preloadAppOpen(),
    ]);
  }

  Future<void> _preloadInterstitial() async {
    if (!isSupportedPlatform ||
        !AdMobInitializer.isInitialized ||
        _isLoadingInterstitial ||
        _interstitialAd != null) {
      return;
    }

    final adUnitId = AdMobConfig.interstitialAdUnitId;
    if (adUnitId == null) return;

    _isLoadingInterstitial = true;
    try {
      await InterstitialAd.load(
        adUnitId: adUnitId,
        request: _buildAdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (InterstitialAd ad) {
            _isLoadingInterstitial = false;
            _interstitialAd?.dispose();
            _interstitialAd = ad;
          },
          onAdFailedToLoad: (LoadAdError error) {
            _isLoadingInterstitial = false;
            _interstitialAd = null;
            AppLogger.warning(
              'MobileAdService',
              'Interstitial preload failed: ${error.message}',
            );
          },
        ),
      );
    } catch (_) {
      _isLoadingInterstitial = false;
    }
  }

  @override
  Future<void> onReceiptSaved() async {
    if (!isSupportedPlatform || !AdMobInitializer.isInitialized) return;
    _savedReceiptsThisSession++;

    // Keep the first saved receipt in a session friction-free; enforce
    // cooldowns and cross-format spacing on subsequent saves.
    if (_savedReceiptsThisSession < 2 || _isShowingFullScreenAd) {
      unawaited(_preloadInterstitial());
      return;
    }

    final now = _clock();
    final cooldownPassed =
        _lastInterstitialShownAt == null ||
        now.difference(_lastInterstitialShownAt!) >= _interstitialCooldown;

    if (!cooldownPassed || !AdLifecycleGuard.canShowInterstitialNow()) {
      unawaited(_preloadInterstitial());
      return;
    }

    final ad = _interstitialAd;
    if (ad == null) {
      unawaited(_preloadInterstitial());
      return;
    }

    _interstitialAd = null;
    _isShowingFullScreenAd = true;
    _lastInterstitialShownAt = now;

    final completer = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdShowedFullScreenContent: (_) {
        AdLifecycleGuard.suppressNextAppOpen();
        AdLifecycleGuard.recordFullScreenAdShown();
      },
      onAdDismissedFullScreenContent: (InterstitialAd dismissedAd) {
        dismissedAd.dispose();
        _isShowingFullScreenAd = false;
        AdLifecycleGuard.markReturnedFromSystemSheet();
        AdLifecycleGuard.recordFullScreenAdShown();
        unawaited(_preloadInterstitial());
        if (!completer.isCompleted) completer.complete();
      },
      onAdFailedToShowFullScreenContent: (InterstitialAd failedAd, AdError _) {
        failedAd.dispose();
        _isShowingFullScreenAd = false;
        AdLifecycleGuard.markReturnedFromSystemSheet();
        unawaited(_preloadInterstitial());
        if (!completer.isCompleted) completer.complete();
      },
    );

    try {
      await ad.show();
      await completer.future.timeout(
        const Duration(minutes: 2),
        onTimeout: () {},
      );
    } catch (_) {
      ad.dispose();
      _isShowingFullScreenAd = false;
      unawaited(_preloadInterstitial());
    }
  }

  Future<void> _preloadAppOpen() async {
    if (!isSupportedPlatform ||
        !AdMobInitializer.isInitialized ||
        _isLoadingAppOpen ||
        _isAppOpenCacheValid) {
      return;
    }

    final adUnitId = AdMobConfig.appOpenAdUnitId;
    if (adUnitId == null) return;

    _appOpenAd?.dispose();
    _appOpenAd = null;
    _isLoadingAppOpen = true;

    try {
      await AppOpenAd.load(
        adUnitId: adUnitId,
        request: _buildAdRequest(),
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (AppOpenAd ad) {
            _isLoadingAppOpen = false;
            _appOpenAd = ad;
            _appOpenLoadedAt = _clock();
          },
          onAdFailedToLoad: (LoadAdError error) {
            _isLoadingAppOpen = false;
            _appOpenAd = null;
            AppLogger.warning(
              'MobileAdService',
              'App Open preload failed: ${error.message}',
            );
          },
        ),
      );
    } catch (_) {
      _isLoadingAppOpen = false;
    }
  }

  bool get _isAppOpenCacheValid {
    if (_appOpenAd == null || _appOpenLoadedAt == null) return false;
    return _clock().difference(_appOpenLoadedAt!) < _maxAppOpenCacheAge;
  }

  @override
  Future<void> onAppResumed() async {
    if (!isSupportedPlatform || !AdMobInitializer.isInitialized) return;

    // Never interrupt initial cold-start onboarding render.
    if (!_hasCompletedInitialResume) {
      _hasCompletedInitialResume = true;
      unawaited(_preloadAppOpen());
      return;
    }

    if (_isShowingFullScreenAd || !AdLifecycleGuard.canShowAppOpenNow()) {
      unawaited(_preloadAppOpen());
      return;
    }

    final now = _clock();
    final cooldownPassed =
        _lastAppOpenShownAt == null ||
        now.difference(_lastAppOpenShownAt!) >= _appOpenCooldown;

    if (!cooldownPassed || !_isAppOpenCacheValid) {
      unawaited(_preloadAppOpen());
      return;
    }

    final ad = _appOpenAd!;
    _appOpenAd = null;
    _appOpenLoadedAt = null;
    _isShowingFullScreenAd = true;
    _lastAppOpenShownAt = now;

    ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
      onAdShowedFullScreenContent: (_) {
        AdLifecycleGuard.recordFullScreenAdShown();
      },
      onAdDismissedFullScreenContent: (AppOpenAd dismissedAd) {
        dismissedAd.dispose();
        _isShowingFullScreenAd = false;
        AdLifecycleGuard.recordFullScreenAdShown();
        unawaited(_preloadAppOpen());
      },
      onAdFailedToShowFullScreenContent: (AppOpenAd failedAd, AdError _) {
        failedAd.dispose();
        _isShowingFullScreenAd = false;
        unawaited(_preloadAppOpen());
      },
    );

    try {
      await ad.show();
    } catch (_) {
      ad.dispose();
      _isShowingFullScreenAd = false;
      unawaited(_preloadAppOpen());
    }
  }

  @override
  void dispose() {
    for (final ad in _cachedRewardedAds.values) {
      ad.dispose();
    }
    _cachedRewardedAds.clear();
    _loadingPlacements.clear();

    _interstitialAd?.dispose();
    _interstitialAd = null;

    _appOpenAd?.dispose();
    _appOpenAd = null;
  }
}
