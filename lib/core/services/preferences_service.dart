import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-sensitive application preferences persisted via SharedPreferences.
/// Never stores PINs, cryptographic keys, or private media metadata.
class PreferencesService {
  PreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const _themeModeKey = 'ui_theme_mode';
  static const _gridColumnsKey = 'gallery_grid_columns';
  static const _onboardingDoneKey = 'onboarding_completed';

  ThemeMode getThemeMode() {
    final raw = _prefs.getString(_themeModeKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    await _prefs.setString(_themeModeKey, value);
  }

  int getGalleryGridColumns() => _prefs.getInt(_gridColumnsKey) ?? 3;

  Future<void> setGalleryGridColumns(int columns) async {
    await _prefs.setInt(_gridColumnsKey, columns.clamp(2, 5));
  }

  bool isOnboardingCompleted() => _prefs.getBool(_onboardingDoneKey) ?? false;

  Future<void> setOnboardingCompleted(bool value) async {
    await _prefs.setBool(_onboardingDoneKey, value);
  }
}

/// Provider overridden in main.dart after SharedPreferences initialization.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in ProviderScope.',
  );
});

final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return PreferencesService(prefs);
});

class GalleryGridColumnsNotifier extends Notifier<int> {
  @override
  int build() {
    return ref.watch(preferencesServiceProvider).getGalleryGridColumns();
  }

  Future<void> setColumns(int columns) async {
    final clamped = columns.clamp(2, 5);
    await ref.read(preferencesServiceProvider).setGalleryGridColumns(clamped);
    state = clamped;
  }
}

final galleryGridColumnsProvider =
    NotifierProvider<GalleryGridColumnsNotifier, int>(
  GalleryGridColumnsNotifier.new,
);
