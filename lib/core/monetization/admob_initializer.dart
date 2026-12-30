import 'admob_config.dart';
import 'admob_initializer_stub.dart'
    if (dart.library.io) 'admob_initializer_io.dart'
    if (dart.library.js_interop) 'admob_initializer_web.dart';

/// Tracks ad-lifecycle boundaries so App Open Ads never fire immediately
/// after external system sheets (Camera, Gallery, Cropper, Native Share) or
/// back-to-back with another full-screen ad.
class AdLifecycleGuard {
  AdLifecycleGuard._();

  static DateTime? _suppressedUntil;
  static DateTime? _lastFullScreenAdAt;

  /// Suppresses App Open Ad presentation for [duration] around expected
  /// external OS transitions (camera capture, gallery picker, share sheet).
  static void suppressNextAppOpen({
    Duration duration = const Duration(seconds: 90),
  }) {
    _suppressedUntil = DateTime.now().add(duration);
  }

  /// Clears any pending OS-transition suppression after returning from a picker,
  /// while adding a brief 5-second grace window so the lifecycle resume callback
  /// ignores the immediate return from Camera/Picker/Share.
  static void markReturnedFromSystemSheet() {
    _suppressedUntil = DateTime.now().add(const Duration(seconds: 5));
  }

  /// Records when a Rewarded, Interstitial, or App Open ad was presented so
  /// full-screen ads are never stacked back-to-back.
  static void recordFullScreenAdShown() {
    _lastFullScreenAdAt = DateTime.now();
  }

  /// Whether an App Open Ad is currently allowed to present on resume.
  static bool canShowAppOpenNow() {
    final now = DateTime.now();
    if (_suppressedUntil != null && now.isBefore(_suppressedUntil!)) {
      return false;
    }
    if (_lastFullScreenAdAt != null &&
        now.difference(_lastFullScreenAdAt!) < const Duration(minutes: 2)) {
      return false;
    }
    return true;
  }

  /// Whether an Interstitial Ad can be shown respecting cross-format cooldowns.
  static bool canShowInterstitialNow({
    Duration crossFormatCooldown = const Duration(seconds: 60),
  }) {
    if (_lastFullScreenAdAt == null) return true;
    return DateTime.now().difference(_lastFullScreenAdAt!) >=
        crossFormatCooldown;
  }
}

/// Platform-safe facade for initializing Google Mobile Ads, iOS ATT, and UMP
/// GDPR consent only on Android and iOS.
class AdMobInitializer {
  AdMobInitializer._();

  static bool _isInitialized = false;

  /// Whether Google Mobile Ads has been successfully initialized on this device.
  static bool get isInitialized => _isInitialized;

  /// Conditionally initializes ATT/UMP consent and Google Mobile Ads on mobile.
  ///
  /// Safely returns `false` on Web without importing or calling native AdMob APIs.
  static Future<bool> initialize() async {
    if (_isInitialized) return true;
    if (!AdMobConfig.isAdMobSupportedPlatform) {
      _isInitialized = false;
      return false;
    }

    _isInitialized = await initializePlatformAdMob();
    return _isInitialized;
  }

  /// Whether UMP GDPR privacy options can be reopened from Settings.
  static Future<bool> isPrivacyOptionsRequired() {
    if (!_isInitialized) return Future<bool>.value(false);
    return isPlatformPrivacyOptionsRequired();
  }

  /// Opens Google's UMP Privacy Options form if available on mobile.
  static Future<void> showPrivacyOptionsForm() {
    if (!_isInitialized) return Future<void>.value();
    return showPlatformPrivacyOptionsForm();
  }

  /// Whether personalized tracking is permitted on the active device.
  static bool get isTrackingAuthorized => isPlatformTrackingAuthorized();
}
