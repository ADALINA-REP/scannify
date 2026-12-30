import 'package:flutter/material.dart';

import 'ad_banner_bar_stub.dart'
    if (dart.library.io) 'ad_banner_bar_io.dart'
    if (dart.library.js_interop) 'ad_banner_bar_stub.dart';

/// Platform-safe Adaptive Banner widget displaying Google AdMob banners on
/// Android and iOS when initialized and non-premium, collapsing cleanly elsewhere.
class AdBannerBar extends StatelessWidget {
  const AdBannerBar({super.key});

  @override
  Widget build(BuildContext context) {
    return buildPlatformAdBannerBar(context);
  }
}
