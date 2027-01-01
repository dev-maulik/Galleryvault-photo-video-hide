import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores sensitive key material in Android Keystore-backed secure storage.
/// Never stores plaintext user PINs.
class KeystoreService {
  KeystoreService([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _biometricDekKey = 'hiddenbox_bio_dek_v1';

  Future<void> saveBiometricDek(SecretKey dek) async {
    final bytes = await dek.extractBytes();
    await _storage.write(
      key: _biometricDekKey,
      value: base64Encode(bytes),
    );
  }

  Future<SecretKey?> loadBiometricDek() async {
    final encoded = await _storage.read(key: _biometricDekKey);
    if (encoded == null || encoded.isEmpty) return null;
    final bytes = Uint8List.fromList(base64Decode(encoded));
    return SecretKey(bytes);
  }

  Future<void> clearBiometricDek() async {
    await _storage.delete(key: _biometricDekKey);
  }
}

final keystoreServiceProvider = Provider<KeystoreService>((ref) {
  return KeystoreService();
});
