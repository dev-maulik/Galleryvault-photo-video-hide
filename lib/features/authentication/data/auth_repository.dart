import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import '../../../core/database/app_database.dart';
import '../../../core/security/crypto_service.dart';
import '../../../core/security/keystore_service.dart';

enum VaultScope {
  primary,
  decoy,
}

class SecurityConfig {
  const SecurityConfig({
    required this.isPinConfigured,
    required this.biometricEnabled,
    required this.autoLockSeconds,
    required this.screenshotProtection,
    required this.faceDownLock,
    this.hasDecoyPin = false,
  });

  final bool isPinConfigured;
  final bool biometricEnabled;
  final int autoLockSeconds;
  final bool screenshotProtection;
  final bool faceDownLock;
  final bool hasDecoyPin;
}

class PinVerificationResult {
  const PinVerificationResult({
    required this.success,
    this.scope,
    this.dek,
  });

  final bool success;
  final VaultScope? scope;
  final SecretKey? dek;
}

/// Manages PIN setup/verification/change, BiometricPrompt authentication,
/// decoy vault credentials, and security attempt logging.
class AuthRepository {
  AuthRepository(
    this._db,
    this._crypto,
    this._keystore,
  );

  final AppDatabase _db;
  final CryptoService _crypto;
  final KeystoreService _keystore;
  final LocalAuthentication _localAuth = LocalAuthentication();

  Future<SecurityConfig> loadConfig() async {
    final db = await _db.database;
    final rows = await db.query('user_security', limit: 1);
    final decoyRows = await db.query('decoy_vault', limit: 1);
    if (rows.isEmpty) {
      return SecurityConfig(
        isPinConfigured: false,
        biometricEnabled: false,
        autoLockSeconds: 60,
        screenshotProtection: true,
        faceDownLock: false,
        hasDecoyPin: decoyRows.isNotEmpty,
      );
    }
    final r = rows.first;
    return SecurityConfig(
      isPinConfigured: true,
      biometricEnabled: (r['biometric_enabled'] as int? ?? 0) == 1,
      autoLockSeconds: r['auto_lock_duration'] as int? ?? 60,
      screenshotProtection: (r['screenshot_protection'] as int? ?? 1) == 1,
      faceDownLock: (r['face_down_lock'] as int? ?? 0) == 1,
      hasDecoyPin: decoyRows.isNotEmpty,
    );
  }

  /// Creates the initial 6-digit PIN, generates a 256-bit DEK, wraps it
  /// with Argon2id(PIN, salt), and persists metadata in SQLite.
  Future<SecretKey> setupPrimaryPin(String pin) async {
    final salt = await _crypto.generateRandomBytes(16);
    final kek = await _crypto.deriveKeyFromPin(pin: pin, salt: salt);
    final dek = await _crypto.generateDataKey();
    final wrapped = await _crypto.wrapKey(dek, kek);

    final db = await _db.database;
    await db.delete('user_security');
    await db.insert('user_security', {
      'pin_salt': base64Encode(salt),
      'encrypted_key_metadata': base64Encode(wrapped),
      'biometric_enabled': 0,
      'auto_lock_duration': 60,
      'screenshot_protection': 1,
      'face_down_lock': 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    return dek;
  }

  /// Sets up a separate Decoy Vault PIN with its own DEK & salt.
  /// Throws [ArgumentError] if [pin] matches the Primary Vault PIN.
  Future<void> setupDecoyPin(String pin) async {
    final primaryCheck = await verifyPin(pin);
    if (primaryCheck.success && primaryCheck.scope == VaultScope.primary) {
      throw ArgumentError('Decoy PIN must differ from your Primary PIN.');
    }
    final salt = await _crypto.generateRandomBytes(16);
    final kek = await _crypto.deriveKeyFromPin(pin: pin, salt: salt);
    final decoyDek = await _crypto.generateDataKey();
    final wrapped = await _crypto.wrapKey(decoyDek, kek);

    final db = await _db.database;
    await db.delete('decoy_vault');
    await db.insert('decoy_vault', {
      'pin_salt': base64Encode(salt),
      'encrypted_credential_metadata': base64Encode(wrapped),
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> clearDecoyPin() async {
    final db = await _db.database;
    await db.delete('decoy_vault');
  }

  /// Verifies [pin] against Primary Vault first, then Decoy Vault.
  Future<PinVerificationResult> verifyPin(String pin) async {
    final db = await _db.database;

    // 1. Try Primary Vault
    final rows = await db.query('user_security', limit: 1);
    if (rows.isNotEmpty) {
      final r = rows.first;
      final salt = Uint8List.fromList(base64Decode(r['pin_salt'] as String));
      final wrapped = Uint8List.fromList(
        base64Decode(r['encrypted_key_metadata'] as String),
      );
      try {
        final kek = await _crypto.deriveKeyFromPin(pin: pin, salt: salt);
        final dek = await _crypto.unwrapKey(wrapped, kek);
        return PinVerificationResult(
          success: true,
          scope: VaultScope.primary,
          dek: dek,
        );
      } catch (_) {
        // Not primary PIN; fall through to check decoy PIN
      }
    }

    // 2. Try Decoy Vault
    final decoyRows = await db.query('decoy_vault', limit: 1);
    if (decoyRows.isNotEmpty) {
      final d = decoyRows.first;
      final salt = Uint8List.fromList(base64Decode(d['pin_salt'] as String));
      final wrapped = Uint8List.fromList(
        base64Decode(d['encrypted_credential_metadata'] as String),
      );
      try {
        final kek = await _crypto.deriveKeyFromPin(pin: pin, salt: salt);
        final dek = await _crypto.unwrapKey(wrapped, kek);
        return PinVerificationResult(
          success: true,
          scope: VaultScope.decoy,
          dek: dek,
        );
      } catch (_) {
        // Invalid PIN
      }
    }

    return const PinVerificationResult(success: false);
  }

  /// Changes the Primary PIN by re-wrapping the existing DEK with a new KEK.
  Future<bool> changePrimaryPin({
    required String currentPin,
    required String newPin,
  }) async {
    final verified = await verifyPin(currentPin);
    if (!verified.success ||
        verified.scope != VaultScope.primary ||
        verified.dek == null) {
      return false;
    }

    final newSalt = await _crypto.generateRandomBytes(16);
    final newKek = await _crypto.deriveKeyFromPin(pin: newPin, salt: newSalt);
    final newWrapped = await _crypto.wrapKey(verified.dek!, newKek);

    final db = await _db.database;
    await db.update('user_security', {
      'pin_salt': base64Encode(newSalt),
      'encrypted_key_metadata': base64Encode(newWrapped),
    });
    return true;
  }

  Future<void> setBiometricEnabled({
    required bool enabled,
    SecretKey? currentDek,
  }) async {
    if (enabled && currentDek != null) {
      await _keystore.saveBiometricDek(currentDek);
    } else if (!enabled) {
      await _keystore.clearBiometricDek();
    }
    final db = await _db.database;
    await db.update('user_security', {
      'biometric_enabled': enabled ? 1 : 0,
    });
  }

  Future<void> updateSecuritySettings({
    int? autoLockSeconds,
    bool? screenshotProtection,
    bool? faceDownLock,
  }) async {
    final db = await _db.database;
    final updates = <String, Object?>{};
    if (autoLockSeconds != null) {
      updates['auto_lock_duration'] = autoLockSeconds;
    }
    if (screenshotProtection != null) {
      updates['screenshot_protection'] = screenshotProtection ? 1 : 0;
    }
    if (faceDownLock != null) {
      updates['face_down_lock'] = faceDownLock ? 1 : 0;
    }
    if (updates.isNotEmpty) {
      await db.update('user_security', updates);
    }
  }

  Future<bool> isBiometricAvailable() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final supported = await _localAuth.isDeviceSupported();
      return canCheck || supported;
    } catch (_) {
      return false;
    }
  }

  Future<SecretKey?> authenticateWithBiometrics() async {
    try {
      final didAuth = await _localAuth.authenticate(
        localizedReason: 'Unlock your HiddenBox Private Vault',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (!didAuth) return null;
      return _keystore.loadBiometricDek();
    } catch (_) {
      return null;
    }
  }

  Future<void> logSecurityEvent({
    required String eventType,
    int attemptCount = 1,
    String? intruderPhotoPath,
    String? details,
  }) async {
    final db = await _db.database;
    await db.insert('security_logs', {
      'event_type': eventType,
      'attempt_timestamp': DateTime.now().millisecondsSinceEpoch,
      'attempt_count': attemptCount,
      'intruder_photo_path': intruderPhotoPath,
      'details': details,
    });
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(cryptoServiceProvider),
    ref.watch(keystoreServiceProvider),
  );
});
