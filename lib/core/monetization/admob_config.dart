import 'package:flutter/foundation.dart';

/// Centralized AdMob configuration separating official Google test ad unit IDs
/// (used in debug/profile builds) from Scannify production ad unit IDs
/// (used in release builds, with optional `--dart-define` overrides).
abstract final class AdMobConfig {
  // ---------------------------------------------------------------------------
  // Official Google Mobile Ads Test Ad Unit IDs
  // ---------------------------------------------------------------------------

  static const String androidTestRewardedAdUnitId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String iosTestRewardedAdUnitId =
      'ca-app-pub-3940256099942544/1712485313';

  static const String androidTestInterstitialAdUnitId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String iosTestInterstitialAdUnitId =
      'ca-app-pub-3940256099942544/4411468910';

  static const String androidTestAppOpenAdUnitId =
      'ca-app-pub-3940256099942544/9257395921';
  static const String iosTestAppOpenAdUnitId =
      'ca-app-pub-3940256099942544/5575463023';

  static const String androidTestBannerAdUnitId =
      'ca-app-pub-3940256099942544/6300978111';
  static const String iosTestBannerAdUnitId =
      'ca-app-pub-3940256099942544/2934735716';

  // ---------------------------------------------------------------------------
  // Scannify Production Ad Unit IDs
  // ---------------------------------------------------------------------------

  static const String _androidProdScanRewardedId = String.fromEnvironment(
    'ADMOB_ANDROID_SCAN_REWARDED_ID',
    defaultValue: 'ca-app-pub-9046523366518719/4041434629',
  );
  static const String _iosProdScanRewardedId = String.fromEnvironment(
    'ADMOB_IOS_SCAN_REWARDED_ID',
    defaultValue: 'ca-app-pub-9046523366518719/5890391271',
  );

  static const String _androidProdExportRewardedId = String.fromEnvironment(
    'ADMOB_ANDROID_EXPORT_REWARDED_ID',
    defaultValue: 'ca-app-pub-9046523366518719/6667597961',
  );
  static const String _iosProdExportRewardedId = String.fromEnvironment(
    'ADMOB_IOS_EXPORT_REWARDED_ID',
    defaultValue: 'ca-app-pub-9046523366518719/9366601850',
  );

  static const String _androidProdInterstitialId = String.fromEnvironment(
    'ADMOB_ANDROID_INTERSTITIAL_ID',
    defaultValue: 'ca-app-pub-9046523366518719/5921492509',
  );
  static const String _iosProdInterstitialId = String.fromEnvironment(
    'ADMOB_IOS_INTERSTITIAL_ID',
    defaultValue: 'ca-app-pub-9046523366518719/8897284838',
  );

  static const String _androidProdAppOpenId = String.fromEnvironment(
    'ADMOB_ANDROID_APP_OPEN_ID',
    defaultValue: 'ca-app-pub-9046523366518719/4985959980',
  );
  static const String _iosProdAppOpenId = String.fromEnvironment(
    'ADMOB_IOS_APP_OPEN_ID',
    defaultValue: 'ca-app-pub-9046523366518719/6271121492',
  );

  static const String _androidProdBannerId = String.fromEnvironment(
    'ADMOB_ANDROID_BANNER_ID',
    defaultValue: 'ca-app-pub-9046523366518719/3654421816',
  );
  static const String _iosProdBannerId = String.fromEnvironment(
    'ADMOB_IOS_BANNER_ID',
    defaultValue: 'ca-app-pub-9046523366518719/7121168737',
  );

  /// Whether Google Mobile Ads is supported on the active runtime platform.
  static bool get isAdMobSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static String? _resolvePlatformUnit({
    required String androidProdId,
    required String androidTestId,
    required String iosProdId,
    required String iosTestId,
  }) {
    if (!isAdMobSupportedPlatform) return null;
    if (defaultTargetPlatform == TargetPlatform.android) {
      return kReleaseMode ? androidProdId : androidTestId;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return kReleaseMode ? iosProdId : iosTestId;
    }
    return null;
  }

  /// Resolves the Rewarded Ad Unit ID for unlocking an extra daily scan.
  static String? get scanRewardedAdUnitId => _resolvePlatformUnit(
    androidProdId: _androidProdScanRewardedId,
    androidTestId: androidTestRewardedAdUnitId,
    iosProdId: _iosProdScanRewardedId,
    iosTestId: iosTestRewardedAdUnitId,
  );

  /// Resolves the Rewarded Ad Unit ID for unlocking CSV/PDF export.
  static String? get exportRewardedAdUnitId => _resolvePlatformUnit(
    androidProdId: _androidProdExportRewardedId,
    androidTestId: androidTestRewardedAdUnitId,
    iosProdId: _iosProdExportRewardedId,
    iosTestId: iosTestRewardedAdUnitId,
  );

  /// Resolves the Interstitial Ad Unit ID shown at natural post-action transitions.
  static String? get interstitialAdUnitId => _resolvePlatformUnit(
    androidProdId: _androidProdInterstitialId,
    androidTestId: androidTestInterstitialAdUnitId,
    iosProdId: _iosProdInterstitialId,
    iosTestId: iosTestInterstitialAdUnitId,
  );

  /// Resolves the App Open Ad Unit ID for cold-start / resume impressions.
  static String? get appOpenAdUnitId => _resolvePlatformUnit(
    androidProdId: _androidProdAppOpenId,
    androidTestId: androidTestAppOpenAdUnitId,
    iosProdId: _iosProdAppOpenId,
    iosTestId: iosTestAppOpenAdUnitId,
  );

  /// Resolves the Adaptive Banner Ad Unit ID for Dashboard & History tabs.
  static String? get bannerAdUnitId => _resolvePlatformUnit(
    androidProdId: _androidProdBannerId,
    androidTestId: androidTestBannerAdUnitId,
    iosProdId: _iosProdBannerId,
    iosTestId: iosTestBannerAdUnitId,
  );
}
