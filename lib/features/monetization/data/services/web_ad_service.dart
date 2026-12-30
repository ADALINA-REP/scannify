import '../../domain/services/ad_service.dart';

/// Web/non-mobile implementation of [AdService] & [FullScreenAdCoordinator]
/// where native Google Mobile Ads SDK is not supported.
class WebAdService implements AdService, FullScreenAdCoordinator {
  const WebAdService();

  @override
  bool get isSupportedPlatform => false;

  @override
  Future<void> preloadRewardedAd(RewardedPlacement placement) async {}

  @override
  Future<AdRewardResult> showRewardedAd(RewardedPlacement placement) async {
    return AdRewardResult(
      outcome: AdRewardOutcome.notRequiredOnPlatform,
      placement: placement,
    );
  }

  @override
  Future<void> warmupFullScreenAds() async {}

  @override
  Future<void> onAppResumed() async {}

  @override
  Future<void> onReceiptSaved() async {}

  @override
  void dispose() {}
}
