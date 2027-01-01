# Technical Architecture — Gallery Vault: HiddenBox

## 1. Overview
**Gallery Vault: HiddenBox** is an offline-first, Android-focused Flutter application built with **feature-based Clean Architecture** and **MVVM** presentation patterns.

- **UI & Design System**: Material 3, dark-first (`#0B0D14` background, `#131622` surface, purple/indigo/blue accents).
- **State Management**: Riverpod 3 (`NotifierProvider`, `Provider`, `AsyncNotifierProvider`).
- **Navigation**: `GoRouter` (`StatefulShellRoute.indexedStack` for persistent 5-tab bottom navigation).
- **Local Persistence**:
  - `sqflite` (SQLite) for structured metadata, albums, trash retention, and security logs.
  - `flutter_secure_storage` + Android Keystore for wrapped cryptographic key material.
  - `shared_preferences` for non-sensitive UI preferences (theme mode, grid columns).
- **Native Android Layer**: Kotlin (`FlutterFragmentActivity` in `com.hiddenbox.galleryvault`) for MediaStore operations, `BiometricPrompt`, `FLAG_SECURE`, launcher activity aliases, and hardware-backed Android Keystore access.

## 2. Directory Structure
```text
lib/
  core/
    constants/      # App constants, route paths, storage directory names
    database/       # SQLite schema, migrations, indexing (AppDatabase)
    routes/         # GoRouter configuration
    services/       # PreferencesService and shared core services
    theme/          # AppColors, AppTheme (dark/light), ThemeModeNotifier
    widgets/        # Reusable M3 buttons, cards, states, dialogs, shell
  features/
    onboarding/     # Splash & onboarding flow
    dashboard/      # Main Gallery dashboard
    gallery/        # Device media browsing & favourites
    albums/         # Device album management
    vault/          # Encrypted private vault
    settings/       # App, gallery, vault, and security settings
    ...             # Subsequent feature modules added phase-by-phase
  main.dart
```

## 3. Dependency List
### Phase 1 (Installed)
- `flutter_riverpod: ^3.5.0` — State management
- `go_router: ^18.2.0` — Declarative routing
- `sqflite: ^2.4.7` — Local SQLite database
- `path: ^1.9.1` — Cross-platform path manipulation
- `path_provider: ^2.1.6` — App-private directory resolution
- `shared_preferences: ^2.5.6` — Non-sensitive UI preferences
- `flutter_secure_storage: ^11.2.0` — Keystore-backed key/metadata storage

### Planned for Later Phases
- **Phase 2**: `photo_manager`, `video_player`, `chewie` (or custom controls), `share_plus`, `permission_handler`
- **Phase 3**: `local_auth`, `sensors_plus` (optional face-down lock)
- **Phase 4–5**: `cryptography` (AES-256-GCM + Argon2id/PBKDF2), `flutter_windowmanager_plus` / native `FLAG_SECURE`
- **Phase 7**: `file_picker`, `camera` (opt-in intruder detection), `open_filex` / PDF viewer
- **Phase 9**: `firebase_core`, `firebase_remote_config`, `google_mobile_ads`, `in_app_purchase`

## 4. Database Schema (SQLite v1)
- `user_security`: PIN salt, encrypted key metadata, biometric flag, auto-lock duration, screenshot protection, face-down lock.
- `albums`: Normal/private album metadata, lock state, `vault_scope` (`primary` / `decoy`).
- `media_items`: Encrypted file paths, original name, MIME type, size, media type, album FK, favourite flag, `vault_scope`.
- `trash_items`: Soft-deleted private items with `deleted_at` and `expires_at` retention timestamps.
- `security_logs`: Failed unlock attempts, timestamps, counts, optional intruder photo path.
- `decoy_vault`: Separate credential metadata for decoy vault scope.
