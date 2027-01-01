/// Application-wide constants for Gallery Vault: HiddenBox.
abstract final class AppConstants {
  static const String appName = 'Gallery Vault: HiddenBox';
  static const String appShortName = 'HiddenBox';
  static const String packageId = 'com.hiddenbox.galleryvault';
  static const String appVersion = '1.0.1';

  // Database
  static const String databaseName = 'hiddenbox_vault.db';
  static const int databaseVersion = 1;

  // Security defaults
  static const int pinLength = 6;
  static const int defaultAutoLockSeconds = 60;
  static const int defaultTrashRetentionDays = 30;

  // In-App Purchase & Subscription Product IDs (Google Play & App Store Connect)
  static const String iapMonthlyId = 'hiddenbox_pro_monthly';
  static const String iapAnnualId = 'hiddenbox_pro_annual';
  static const String iapLifetimeId = 'hiddenbox_pro_lifetime';

  static const Set<String> allIapProductIds = {
    iapMonthlyId,
    iapAnnualId,
    iapLifetimeId,
  };

  // Private storage subdirectories (inside app-private files dir)
  static const String vaultMediaDir = 'vault_media';
  static const String vaultThumbsDir = 'vault_thumbs';
  static const String decoyMediaDir = 'decoy_media';
  static const String decoyThumbsDir = 'decoy_thumbs';
  static const String documentsDir = 'vault_docs';
  static const String intruderPhotosDir = 'intruder_photos';
  static const String backupExportsDir = 'vault_backups';
}

/// Named route paths used by GoRouter.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String gallery = '/gallery';
  static const String albums = '/albums';
  static const String vault = '/vault';
  static const String favourites = '/favourites';
  static const String settings = '/settings';
}
