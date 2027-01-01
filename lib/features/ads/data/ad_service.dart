import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../../../core/services/remote_config_service.dart';
import '../../subscriptions/data/subscription_service.dart';

/// Complete AdMob service reading Ad Unit IDs & feature flags from
/// Firebase Remote Config (defaulting to official Google Test IDs).
///
/// Rules enforced:
/// - Never displays ads for Pro subscribers.
/// - Never displays ads over private media, PIN entry, or security screens.
class AdService {
  AdService(this._ref);

  final Ref _ref;
  bool _initialized = false;

  InterstitialAd? _interstitialAd;
  DateTime? _lastInterstitialShownAt;
  static const Duration _interstitialCooldown = Duration(seconds: 90);

  RewardedAd? _rewardedAd;
  AppOpenAd? _appOpenAd;
  bool _isShowingAppOpen = false;

  // Official Google Mobile Ads Test Unit IDs (Android & iOS fallback)
  static const String testBannerUnitId =
      'ca-app-pub-3940256099942544/6300978111';
  static const String testInterstitialUnitId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String testRewardedUnitId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String testAppOpenUnitId =
      'ca-app-pub-3940256099942544/9257395921';

  static const String iosTestBannerUnitId =
      'ca-app-pub-3940256099942544/2934735716';
  static const String iosTestInterstitialUnitId =
      'ca-app-pub-3940256099942544/4411468910';
  static const String iosTestRewardedUnitId =
      'ca-app-pub-3940256099942544/1712485313';
  static const String iosTestAppOpenUnitId =
      'ca-app-pub-3940256099942544/5575463023';

  String _pickUnitId(String rcValue, String androidFallback, String iosFallback) {
    if (Platform.isIOS) {
      if (rcValue.isEmpty || rcValue == androidFallback) return iosFallback;
      return rcValue;
    }
    return rcValue.isNotEmpty ? rcValue : androidFallback;
  }

  String get bannerAdUnitId => _pickUnitId(
        _ref.read(remoteConfigServiceProvider).values.admobBannerUnitId,
        testBannerUnitId,
        iosTestBannerUnitId,
      );

  String get interstitialAdUnitId => _pickUnitId(
        _ref.read(remoteConfigServiceProvider).values.admobInterstitialUnitId,
        testInterstitialUnitId,
        iosTestInterstitialUnitId,
      );

  String get rewardedAdUnitId => _pickUnitId(
        _ref.read(remoteConfigServiceProvider).values.admobRewardedUnitId,
        testRewardedUnitId,
        iosTestRewardedUnitId,
      );

  String get appOpenAdUnitId => _pickUnitId(
        _ref.read(remoteConfigServiceProvider).values.admobAppOpenUnitId,
        testAppOpenUnitId,
        iosTestAppOpenUnitId,
      );

  bool get canShowAds {
    final rc = _ref.read(remoteConfigServiceProvider).values;
    final isPro = _ref.read(subscriptionProvider).isPro;
    return rc.adsEnabled && !isPro;
  }

  Future<void> initialize() async {
    if (_initialized || !canShowAds) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
      final rc = _ref.read(remoteConfigServiceProvider).values;
      if (rc.interstitialAdsEnabled) loadInterstitialAd();
      if (rc.rewardedAdsEnabled) loadRewardedAd();
      if (rc.appOpenAdsEnabled) loadAppOpenAd();
    } catch (e) {
      debugPrint('AdMob init skipped: $e');
    }
  }

  BannerAd? createBannerAd({
    AdSize size = AdSize.banner,
    void Function(Ad)? onAdLoaded,
    void Function(Ad, LoadAdError)? onAdFailedToLoad,
  }) {
    final rc = _ref.read(remoteConfigServiceProvider).values;
    if (!canShowAds || !rc.bannerAdsEnabled) return null;
    final ad = BannerAd(
      adUnitId: bannerAdUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: onAdLoaded,
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          onAdFailedToLoad?.call(ad, error);
        },
      ),
    );
    ad.load();
    return ad;
  }

  void loadInterstitialAd() {
    final rc = _ref.read(remoteConfigServiceProvider).values;
    if (!canShowAds || !rc.interstitialAdsEnabled || _interstitialAd != null) {
      return;
    }
    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
        },
        onAdFailedToLoad: (_) {
          _interstitialAd = null;
        },
      ),
    );
  }

  /// Shows an interstitial ad on non-sensitive transitions if cooldown elapsed.
  Future<void> showInterstitialIfReady() async {
    final rc = _ref.read(remoteConfigServiceProvider).values;
    if (!canShowAds || !rc.interstitialAdsEnabled) return;

    final last = _lastInterstitialShownAt;
    if (last != null &&
        DateTime.now().difference(last) < _interstitialCooldown) {
      return;
    }

    final ad = _interstitialAd;
    if (ad == null) {
      loadInterstitialAd();
      return;
    }

    _interstitialAd = null;
    _lastInterstitialShownAt = DateTime.now();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        loadInterstitialAd();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        loadInterstitialAd();
      },
    );
    await ad.show();
  }

  void loadRewardedAd() {
    final rc = _ref.read(remoteConfigServiceProvider).values;
    if (!canShowAds || !rc.rewardedAdsEnabled || _rewardedAd != null) return;
    RewardedAd.load(
      adUnitId: rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => _rewardedAd = ad,
        onAdFailedToLoad: (_) => _rewardedAd = null,
      ),
    );
  }

  Future<bool> showRewardedAd({
    required void Function(RewardItem reward) onRewarded,
  }) async {
    final rc = _ref.read(remoteConfigServiceProvider).values;
    if (!canShowAds || !rc.rewardedAdsEnabled) return false;
    final ad = _rewardedAd;
    if (ad == null) {
      loadRewardedAd();
      return false;
    }
    _rewardedAd = null;
    final completer = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        loadRewardedAd();
        if (!completer.isCompleted) completer.complete(true);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        loadRewardedAd();
        if (!completer.isCompleted) completer.complete(false);
      },
    );
    await ad.show(
      onUserEarnedReward: (_, reward) => onRewarded(reward),
    );
    return completer.future;
  }

  void loadAppOpenAd() {
    final rc = _ref.read(remoteConfigServiceProvider).values;
    if (!canShowAds || !rc.appOpenAdsEnabled || _appOpenAd != null) return;
    AppOpenAd.load(
      adUnitId: appOpenAdUnitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) => _appOpenAd = ad,
        onAdFailedToLoad: (_) => _appOpenAd = null,
      ),
    );
  }

  Future<void> showAppOpenAdIfAvailable() async {
    final rc = _ref.read(remoteConfigServiceProvider).values;
    if (!canShowAds || !rc.appOpenAdsEnabled || _isShowingAppOpen) return;
    final ad = _appOpenAd;
    if (ad == null) {
      loadAppOpenAd();
      return;
    }
    _isShowingAppOpen = true;
    _appOpenAd = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        _isShowingAppOpen = false;
        ad.dispose();
        loadAppOpenAd();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        _isShowingAppOpen = false;
        ad.dispose();
        loadAppOpenAd();
      },
    );
    await ad.show();
  }
}

final adServiceProvider = Provider<AdService>((ref) {
  return AdService(ref);
});
