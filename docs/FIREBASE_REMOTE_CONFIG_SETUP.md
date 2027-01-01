# Firebase Remote Config Setup — Gallery Vault: HiddenBox

## 1. Firebase Project Configuration
- **Project ID**: `gallery-vault-2b178`
- **Android Package Name**: `com.hiddenbox.galleryvault`
- **Config File**: `android/app/google-services.json`
- **Services Used**: Firebase Remote Config **only** (no Firestore, no Firebase Storage, no Realtime Database).

## 2. Import Remote Config Template
1. Open the [Firebase Console](https://console.firebase.google.com/) and select project `gallery-vault-2b178`.
2. Navigate to **Run → Remote Config**.
3. Click the `⋮` (more options) menu and select **Import from JSON** (or **Publish from file**).
4. Upload [remote_config_template.json](./remote_config_template.json).
5. Click **Publish changes**.

## 3. Security Rules for Remote Config
- **Never** store user PINs, encryption keys, salts, or private media metadata in Remote Config.
- Use Remote Config strictly for feature flags, ad switches, maintenance notices, minimum app version, and free-tier vault limits.
- Pro subscription entitlement is verified via Google Play Billing (`in_app_purchase`), never via Remote Config alone.
