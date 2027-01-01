import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../../../core/services/remote_config_service.dart';
import '../../subscriptions/data/subscription_service.dart';
import '../data/ad_service.dart';

/// Displays an AdMob banner on non-sensitive screens when enabled via
/// Remote Config and the user is not a Pro subscriber.
class BannerAdWidget extends ConsumerStatefulWidget {
  const BannerAdWidget({super.key});

  @override
  ConsumerState<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends ConsumerState<BannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadAd);
  }

  void _loadAd() {
    if (!mounted) return;
    final adService = ref.read(adServiceProvider);
    final ad = adService.createBannerAd(
      size: AdSize.banner,
      onAdLoaded: (_) {
        if (mounted) setState(() => _isLoaded = true);
      },
      onAdFailedToLoad: (_, _) {
        if (mounted) {
          setState(() {
            _isLoaded = false;
            _bannerAd = null;
          });
        }
      },
    );
    if (ad != null) {
      setState(() => _bannerAd = ad);
    }
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<RemoteConfigValues>(remoteConfigValuesProvider, (prev, next) {
      if (next.adsEnabled && next.bannerAdsEnabled && _bannerAd == null) {
        _loadAd();
      }
    });
    final rc = ref.watch(remoteConfigValuesProvider);
    final isPro = ref.watch(subscriptionProvider).isPro;
    final ad = _bannerAd;
    if (isPro || !rc.adsEnabled || !rc.bannerAdsEnabled || !_isLoaded || ad == null) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      top: false,
      child: Container(
        alignment: Alignment.center,
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
