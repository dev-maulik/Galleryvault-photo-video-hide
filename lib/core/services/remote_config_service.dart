import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../firebase_options.dart';

/// Snapshot of Remote Config flags with safe offline defaults.
/// Never contains PINs, encryption keys, or private media metadata.
class RemoteConfigValues {
  const RemoteConfigValues({
    this.adsEnabled = false,
    this.bannerAdsEnabled = false,
    this.interstitialAdsEnabled = false,
    this.appOpenAdsEnabled = false,
    this.rewardedAdsEnabled = false,
    this.maintenanceMode = false,
    this.minimumAppVersion = '1.0.0',
    this.forceUpdate = false,
    this.freeVaultLimitMb = 500,
    this.proFeaturesEnabled = true,
    this.calculatorModeEnabled = true,
    this.intruderDetectionEnabled = true,
    this.backupEnabled = true,
    this.subscriptionScreenEnabled = true,
    this.admobBannerUnitId = 'ca-app-pub-3940256099942544/6300978111',
    this.admobInterstitialUnitId = 'ca-app-pub-3940256099942544/1033173712',
    this.admobRewardedUnitId = 'ca-app-pub-3940256099942544/5224354917',
    this.admobAppOpenUnitId = 'ca-app-pub-3940256099942544/9257395921',
  });

  final bool adsEnabled;
  final bool bannerAdsEnabled;
  final bool interstitialAdsEnabled;
  final bool appOpenAdsEnabled;
  final bool rewardedAdsEnabled;
  final bool maintenanceMode;
  final String minimumAppVersion;
  final bool forceUpdate;
  final int freeVaultLimitMb;
  final bool proFeaturesEnabled;
  final bool calculatorModeEnabled;
  final bool intruderDetectionEnabled;
  final bool backupEnabled;
  final bool subscriptionScreenEnabled;
  final String admobBannerUnitId;
  final String admobInterstitialUnitId;
  final String admobRewardedUnitId;
  final String admobAppOpenUnitId;
}

/// Dedicated Firebase Remote Config service with safe offline fallback.
class RemoteConfigService {
  RemoteConfigValues _values = const RemoteConfigValues();
  RemoteConfigValues get values => _values;

  String? _lastError;
  String? get lastError => _lastError;

  RemoteConfigFetchStatus _lastFetchStatus = RemoteConfigFetchStatus.noFetchYet;
  RemoteConfigFetchStatus get lastFetchStatus => _lastFetchStatus;

  DateTime? _lastFetchTime;
  DateTime? get lastFetchTime => _lastFetchTime;

  ValueSource _valueSource = ValueSource.valueStatic;
  ValueSource get valueSource => _valueSource;

  static const Map<String, Object> _defaults = {
    'ads_enabled': false,
    'banner_ads_enabled': false,
    'interstitial_ads_enabled': false,
    'app_open_ads_enabled': false,
    'rewarded_ads_enabled': false,
    'maintenance_mode': false,
    'minimum_app_version': '1.0.0',
    'force_update': false,
    'free_vault_limit_mb': 500,
    'pro_features_enabled': true,
    'calculator_mode_enabled': true,
    'intruder_detection_enabled': true,
    'backup_enabled': true,
    'subscription_screen_enabled': true,
    'admob_banner_unit_id': 'ca-app-pub-3940256099942544/6300978111',
    'admob_interstitial_unit_id': 'ca-app-pub-3940256099942544/1033173712',
    'admob_rewarded_unit_id': 'ca-app-pub-3940256099942544/5224354917',
    'admob_app_open_unit_id': 'ca-app-pub-3940256099942544/9257395921',
  };

  Future<void> initialize() async {
    await _fetchInternal(forceImmediate: false);
  }

  /// Forces an immediate Remote Config fetch bypassing the cache interval.
  Future<void> forceRefresh() async {
    await _fetchInternal(forceImmediate: true);
  }

  Future<void> _fetchInternal({required bool forceImmediate}) async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 15),
          minimumFetchInterval: (kDebugMode || forceImmediate)
              ? Duration.zero
              : const Duration(minutes: 5),
        ),
      );
      await rc.setDefaults(_defaults);
      await rc.fetchAndActivate();

      _lastError = null;
      _lastFetchStatus = rc.lastFetchStatus;
      _lastFetchTime = rc.lastFetchTime;
      _valueSource = rc.getValue('ads_enabled').source;

      _values = RemoteConfigValues(
        adsEnabled: rc.getBool('ads_enabled'),
        bannerAdsEnabled: rc.getBool('banner_ads_enabled'),
        interstitialAdsEnabled: rc.getBool('interstitial_ads_enabled'),
        appOpenAdsEnabled: rc.getBool('app_open_ads_enabled'),
        rewardedAdsEnabled: rc.getBool('rewarded_ads_enabled'),
        maintenanceMode: rc.getBool('maintenance_mode'),
        minimumAppVersion: rc.getString('minimum_app_version'),
        forceUpdate: rc.getBool('force_update'),
        freeVaultLimitMb: rc.getInt('free_vault_limit_mb'),
        proFeaturesEnabled: rc.getBool('pro_features_enabled'),
        calculatorModeEnabled: rc.getBool('calculator_mode_enabled'),
        intruderDetectionEnabled: rc.getBool('intruder_detection_enabled'),
        backupEnabled: rc.getBool('backup_enabled'),
        subscriptionScreenEnabled: rc.getBool('subscription_screen_enabled'),
        admobBannerUnitId: rc.getString('admob_banner_unit_id'),
        admobInterstitialUnitId: rc.getString('admob_interstitial_unit_id'),
        admobRewardedUnitId: rc.getString('admob_rewarded_unit_id'),
        admobAppOpenUnitId: rc.getString('admob_app_open_unit_id'),
      );
    } catch (e) {
      // Offline or unsupported platform: keep safe defaults and record error.
      _lastError = e.toString();
      _values = const RemoteConfigValues();
    }
  }
}

final remoteConfigServiceProvider = Provider<RemoteConfigService>((ref) {
  return RemoteConfigService();
});

/// Reactive Remote Config snapshot so UI widgets (like ads) update once
/// Firebase Remote Config finishes fetching after startup.
class RemoteConfigValuesNotifier extends Notifier<RemoteConfigValues> {
  @override
  RemoteConfigValues build() => ref.read(remoteConfigServiceProvider).values;

  void refresh() {
    state = ref.read(remoteConfigServiceProvider).values;
  }
}

final remoteConfigValuesProvider =
    NotifierProvider<RemoteConfigValuesNotifier, RemoteConfigValues>(
  RemoteConfigValuesNotifier.new,
);
