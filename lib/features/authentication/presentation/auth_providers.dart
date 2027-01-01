import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/native_bridge_service.dart';
import '../../../core/services/preferences_service.dart';
import '../data/auth_repository.dart';

class AuthState {
  const AuthState({
    this.isLoading = true,
    this.config = const SecurityConfig(
      isPinConfigured: false,
      biometricEnabled: false,
      autoLockSeconds: 60,
      screenshotProtection: true,
      faceDownLock: false,
    ),
    this.isUnlocked = false,
    this.activeScope = VaultScope.primary,
    this.activeDek,
    this.failedAttempts = 0,
    this.lockoutUntil,
    this.calculatorDisguiseEnabled = false,
  });

  final bool isLoading;
  final SecurityConfig config;
  final bool isUnlocked;
  final VaultScope activeScope;
  final SecretKey? activeDek;
  final int failedAttempts;
  final DateTime? lockoutUntil;
  final bool calculatorDisguiseEnabled;

  bool get isLockedOut =>
      lockoutUntil != null && DateTime.now().isBefore(lockoutUntil!);

  Duration get remainingLockout {
    if (lockoutUntil == null) return Duration.zero;
    final diff = lockoutUntil!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  AuthState copyWith({
    bool? isLoading,
    SecurityConfig? config,
    bool? isUnlocked,
    VaultScope? activeScope,
    SecretKey? activeDek,
    bool clearDek = false,
    int? failedAttempts,
    DateTime? lockoutUntil,
    bool clearLockout = false,
    bool? calculatorDisguiseEnabled,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      config: config ?? this.config,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      activeScope: activeScope ?? this.activeScope,
      activeDek: clearDek ? null : (activeDek ?? this.activeDek),
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockoutUntil:
          clearLockout ? null : (lockoutUntil ?? this.lockoutUntil),
      calculatorDisguiseEnabled:
          calculatorDisguiseEnabled ?? this.calculatorDisguiseEnabled,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  static const _calcDisguiseKey = 'calculator_disguise_enabled';
  static const _failedAttemptsKey = 'auth_failed_attempts';
  static const _lockoutUntilKey = 'auth_lockout_until_ms';
  bool _suppressAutoLock = false;

  @override
  AuthState build() {
    Future<void>.microtask(load);
    return const AuthState();
  }

  Future<void> load() async {
    final repo = ref.read(authRepositoryProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    final config = await repo.loadConfig();
    final calcEnabled = prefs.getBool(_calcDisguiseKey) ?? false;
    final failedAttempts = prefs.getInt(_failedAttemptsKey) ?? 0;
    final lockoutMs = prefs.getInt(_lockoutUntilKey);
    final lockoutUntil = lockoutMs != null
        ? DateTime.fromMillisecondsSinceEpoch(lockoutMs)
        : null;
    state = state.copyWith(
      isLoading: false,
      config: config,
      calculatorDisguiseEnabled: calcEnabled,
      failedAttempts: failedAttempts,
      lockoutUntil: lockoutUntil,
      clearLockout: lockoutUntil == null || DateTime.now().isAfter(lockoutUntil),
    );
  }

  Future<void> setupPrimaryPin(String pin) async {
    final repo = ref.read(authRepositoryProvider);
    final dek = await repo.setupPrimaryPin(pin);
    final config = await repo.loadConfig();
    state = state.copyWith(
      config: config,
      isUnlocked: true,
      activeScope: VaultScope.primary,
      activeDek: dek,
      failedAttempts: 0,
      clearLockout: true,
    );
    await _syncSecureFlag(true);
  }

  Future<bool> verifyAndUnlock(String pin) async {
    if (state.isLockedOut) return false;

    final repo = ref.read(authRepositoryProvider);
    final result = await repo.verifyPin(pin);
    if (result.success && result.dek != null && result.scope != null) {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.remove(_failedAttemptsKey);
      await prefs.remove(_lockoutUntilKey);
      state = state.copyWith(
        isUnlocked: true,
        activeScope: result.scope,
        activeDek: result.dek,
        failedAttempts: 0,
        clearLockout: true,
      );
      await _syncSecureFlag(true);
      return true;
    }

    final attempts = state.failedAttempts + 1;
    DateTime? lockout;
    if (attempts >= 7) {
      lockout = DateTime.now().add(const Duration(minutes: 5));
    } else if (attempts >= 5) {
      lockout = DateTime.now().add(const Duration(minutes: 2));
    } else if (attempts >= 3) {
      lockout = DateTime.now().add(const Duration(seconds: 30));
    }

    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setInt(_failedAttemptsKey, attempts);
    if (lockout != null) {
      await prefs.setInt(_lockoutUntilKey, lockout.millisecondsSinceEpoch);
    }

    await repo.logSecurityEvent(
      eventType: 'FAILED_PIN',
      attemptCount: attempts,
      details: lockout != null ? 'Progressive lockout triggered' : null,
    );

    state = state.copyWith(
      failedAttempts: attempts,
      lockoutUntil: lockout,
    );
    return false;
  }

  Future<bool> unlockWithBiometrics() async {
    if (!state.config.biometricEnabled || state.isLockedOut) return false;
    final repo = ref.read(authRepositoryProvider);
    final dek = await repo.authenticateWithBiometrics();
    if (dek == null) return false;

    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove(_failedAttemptsKey);
    await prefs.remove(_lockoutUntilKey);
    state = state.copyWith(
      isUnlocked: true,
      activeScope: VaultScope.primary,
      activeDek: dek,
      failedAttempts: 0,
      clearLockout: true,
    );
    await _syncSecureFlag(true);
    return true;
  }

  Future<T> runWithoutAutoLock<T>(Future<T> Function() action) async {
    _suppressAutoLock = true;
    try {
      return await action();
    } finally {
      _suppressAutoLock = false;
    }
  }

  Future<void> lockIfBackgrounded() async {
    if (_suppressAutoLock || !state.isUnlocked) return;
    await lock();
  }

  Future<void> lock() async {
    state = state.copyWith(
      isUnlocked: false,
      clearDek: true,
    );
    await _syncSecureFlag(false);
  }

  Future<bool> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    final ok = await ref
        .read(authRepositoryProvider)
        .changePrimaryPin(currentPin: currentPin, newPin: newPin);
    if (ok) {
      await load();
    }
    return ok;
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await ref.read(authRepositoryProvider).setBiometricEnabled(
          enabled: enabled,
          currentDek: state.activeDek,
        );
    await load();
  }

  Future<void> updateSecuritySettings({
    int? autoLockSeconds,
    bool? screenshotProtection,
    bool? faceDownLock,
  }) async {
    await ref.read(authRepositoryProvider).updateSecuritySettings(
          autoLockSeconds: autoLockSeconds,
          screenshotProtection: screenshotProtection,
          faceDownLock: faceDownLock,
        );
    await load();
    if (state.isUnlocked) {
      await _syncSecureFlag(true);
    }
  }

  Future<void> setCalculatorDisguise(bool enabled) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_calcDisguiseKey, enabled);
    state = state.copyWith(calculatorDisguiseEnabled: enabled);
  }

  Future<void> _syncSecureFlag(bool inSensitiveArea) async {
    final shouldSecure = inSensitiveArea && state.config.screenshotProtection;
    await ref.read(nativeBridgeServiceProvider).setSecureFlag(shouldSecure);
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
