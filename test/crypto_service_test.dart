import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gallery_vault_hiddenbox/core/security/crypto_service.dart';

void main() {
  late CryptoService crypto;

  setUp(() {
    crypto = CryptoService();
  });

  test('AES-256-GCM encrypts & decrypts with unique random nonces', () async {
    final key = await crypto.generateDataKey();
    final plain = Uint8List.fromList(utf8.encode('Secret vault photo bytes'));

    final enc1 = await crypto.encryptBytes(plain, key);
    final enc2 = await crypto.encryptBytes(plain, key);

    // Unique 12-byte nonces ensure identical plaintext produces distinct ciphertexts
    expect(enc1.sublist(0, 12), isNot(equals(enc2.sublist(0, 12))));

    final dec1 = await crypto.decryptBytes(enc1, key);
    final dec2 = await crypto.decryptBytes(enc2, key);
    expect(dec1, equals(plain));
    expect(dec2, equals(plain));
  });

  test('Tampered ciphertext fails AES-256-GCM authentication', () async {
    final key = await crypto.generateDataKey();
    final plain = Uint8List.fromList(utf8.encode('Integrity check payload'));
    final encrypted = await crypto.encryptBytes(plain, key);

    // Flip a bit in the ciphertext body
    encrypted[15] ^= 0xFF;

    expect(
      () => crypto.decryptBytes(encrypted, key),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });

  test('Argon2id PIN key derivation wraps and unwraps DEK', () async {
    final salt = await crypto.generateRandomBytes(16);
    final kek = await crypto.deriveKeyFromPin(pin: '258963', salt: salt);
    final dek = await crypto.generateDataKey();

    final wrapped = await crypto.wrapKey(dek, kek);
    final unwrapped = await crypto.unwrapKey(wrapped, kek);

    expect(await unwrapped.extractBytes(), equals(await dek.extractBytes()));

    // Wrong PIN fails to unwrap
    final wrongKek = await crypto.deriveKeyFromPin(pin: '111111', salt: salt);
    expect(
      () => crypto.unwrapKey(wrapped, wrongKek),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });
}
