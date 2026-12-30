import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../logging/app_logger.dart';

const MethodChannel _attChannel = MethodChannel('com.scannify/att');
const int _attStatusAuthorized = 3;
int? _attStatus;

/// Returns whether tracking is authorized for personalized ads.
bool isPlatformTrackingAuthorized() {
  if (!Platform.isIOS) return true;
  return _attStatus == _attStatusAuthorized;
}

/// Requests iOS ATT authorization, updates Google UMP GDPR consent if needed,
/// and initializes the Google Mobile Ads SDK safely without blocking startup.
Future<bool> initializePlatformAdMob() async {
  if (!Platform.isAndroid && !Platform.isIOS) {
    return false;
  }

  if (Platform.isIOS) {
    await _requestIosTrackingAuthorization();
  }

  await _gatherUmpConsentSafely();

  try {
    await MobileAds.instance.initialize();
    AppLogger.info(
      'AdMobInitializer',
      'Google Mobile Ads initialized successfully.',
    );
    return true;
  } catch (e, stackTrace) {
    AppLogger.error(
      'AdMobInitializer',
      'Failed to initialize Google Mobile Ads SDK.',
      e,
      stackTrace,
    );
    return false;
  }
}

Future<void> _requestIosTrackingAuthorization() async {
  try {
    final status = await _attChannel
        .invokeMethod<int>('requestTrackingAuthorization')
        .timeout(const Duration(seconds: 10));
    _attStatus = status ?? 2;
  } catch (e) {
    AppLogger.warning(
      'AdMobInitializer',
      'iOS ATT authorization check skipped: $e',
    );
    _attStatus = 2;
  }
}

Future<void> _gatherUmpConsentSafely() async {
  final completer = Completer<void>();

  try {
    final params = ConsentRequestParameters();
    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      () async {
        try {
          await ConsentForm.loadAndShowConsentFormIfRequired((FormError? err) {
            if (err != null) {
              AppLogger.warning(
                'AdMobInitializer',
                'UMP consent form closed with error: ${err.message}',
              );
            }
            if (!completer.isCompleted) completer.complete();
          });
        } catch (e) {
          AppLogger.warning(
            'AdMobInitializer',
            'UMP loadAndShowConsentFormIfRequired skipped: $e',
          );
          if (!completer.isCompleted) completer.complete();
        }
      },
      (FormError error) {
        AppLogger.warning(
          'AdMobInitializer',
          'UMP consent info update failed (likely offline): ${error.message}',
        );
        if (!completer.isCompleted) completer.complete();
      },
    );
  } catch (e) {
    AppLogger.warning('AdMobInitializer', 'UMP consent skipped: $e');
    if (!completer.isCompleted) completer.complete();
  }

  // Never stall app launch if the device is offline or Google UMP times out.
  await completer.future.timeout(
    const Duration(seconds: 4),
    onTimeout: () {},
  );
}

Future<bool> isPlatformPrivacyOptionsRequired() async {
  try {
    final status =
        await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
    return status == PrivacyOptionsRequirementStatus.required;
  } catch (_) {
    return false;
  }
}

Future<void> showPlatformPrivacyOptionsForm() async {
  final completer = Completer<void>();
  try {
    await ConsentForm.showPrivacyOptionsForm((FormError? err) {
      if (err != null) {
        AppLogger.warning(
          'AdMobInitializer',
          'Privacy options form error: ${err.message}',
        );
      }
      if (!completer.isCompleted) completer.complete();
    });
  } catch (_) {
    if (!completer.isCompleted) completer.complete();
  }
  return completer.future;
}
