import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../../../core/design_system/tokens/app_colors.dart';
import '../../../../core/monetization/admob_config.dart';
import '../../../../core/monetization/admob_initializer.dart';
import '../../../../core/providers/core_providers.dart';

Widget buildPlatformAdBannerBar(BuildContext context) {
  return const _MobileAdaptiveBannerBar();
}

class _MobileAdaptiveBannerBar extends ConsumerStatefulWidget {
  const _MobileAdaptiveBannerBar();

  @override
  ConsumerState<_MobileAdaptiveBannerBar> createState() =>
      _MobileAdaptiveBannerBarState();
}

class _MobileAdaptiveBannerBarState
    extends ConsumerState<_MobileAdaptiveBannerBar> {
  BannerAd? _bannerAd;
  AdSize? _adSize;
  bool _isLoaded = false;
  bool _isLoading = false;
  int? _lastLoadedWidth;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadBannerIfReady();
  }

  Future<void> _loadBannerIfReady() async {
    if (!AdMobConfig.isAdMobSupportedPlatform ||
        !AdMobInitializer.isInitialized) {
      return;
    }

    final isAdFree =
        ref.read(premiumServiceProvider).currentEntitlements.isAdFree;
    if (isAdFree) return;

    final adUnitId = AdMobConfig.bannerAdUnitId;
    if (adUnitId == null) return;

    final width = MediaQuery.sizeOf(context).width.truncate();
    if (width <= 0 || _isLoading || _lastLoadedWidth == width) return;

    _isLoading = true;
    _lastLoadedWidth = width;

    try {
      final adaptiveSize =
          await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width);
      if (!mounted || adaptiveSize == null) {
        _isLoading = false;
        return;
      }

      _bannerAd?.dispose();
      _isLoaded = false;

      final banner = BannerAd(
        adUnitId: adUnitId,
        size: adaptiveSize,
        request: AdRequest(
          nonPersonalizedAds: !AdMobInitializer.isTrackingAuthorized,
        ),
        listener: BannerAdListener(
          onAdLoaded: (Ad ad) {
            if (!mounted) {
              ad.dispose();
              return;
            }
            setState(() {
              _bannerAd = ad as BannerAd;
              _adSize = adaptiveSize;
              _isLoaded = true;
              _isLoading = false;
            });
          },
          onAdFailedToLoad: (Ad ad, LoadAdError _) {
            ad.dispose();
            if (!mounted) return;
            setState(() {
              _bannerAd = null;
              _isLoaded = false;
              _isLoading = false;
            });
          },
        ),
      );

      await banner.load();
    } catch (_) {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final premiumAsync = ref.watch(premiumEntitlementsStreamProvider);
    final isAdFree = premiumAsync.valueOrNull?.isAdFree ?? false;

    if (isAdFree ||
        !AdMobInitializer.isInitialized ||
        !_isLoaded ||
        _bannerAd == null ||
        _adSize == null) {
      return const SizedBox.shrink();
    }

    final colors = context.scannifyColors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      decoration: BoxDecoration(
        color: colors.primaryBackground,
        border: Border(top: BorderSide(color: colors.border, width: 0.75)),
      ),
      alignment: Alignment.center,
      child: SizedBox(
        width: _adSize!.width.toDouble(),
        height: _adSize!.height.toDouble(),
        child: AdWidget(ad: _bannerAd!),
      ),
    );
  }
}
