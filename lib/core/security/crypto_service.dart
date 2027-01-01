import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cryptographic engine providing AES-256-GCM authenticated encryption,
/// Argon2id PIN key derivation, and secure random key generation.
class CryptoService {
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Argon2id _argon2id = Argon2id(
    parallelism: 1,
    memory: 8192, // 8 MiB memory-hard KDF
    iterations: 2,
    hashLength: 32,
  );

  static const int nonceLength = 12;
  static const int macLength = 16;

  /// Generates cryptographically secure random bytes.
  Future<Uint8List> generateRandomBytes(int length) async {
    final secretKey = await _aesGcm.newSecretKey();
    final bytes = await secretKey.extractBytes();
    if (length <= bytes.length) {
      return Uint8List.fromList(bytes.sublist(0, length));
    }
    final out = BytesBuilder();
    while (out.length < length) {
      final k = await _aesGcm.newSecretKey();
      out.add(await k.extractBytes());
    }
    return Uint8List.fromList(out.toBytes().sublist(0, length));
  }

  /// Generates a fresh 256-bit Data Encryption Key (DEK).
  Future<SecretKey> generateDataKey() {
    return _aesGcm.newSecretKey();
  }

  /// Derives a 256-bit Key Encryption Key (KEK) from a user PIN and salt using Argon2id.
  Future<SecretKey> deriveKeyFromPin({
    required String pin,
    required List<int> salt,
  }) async {
    return _argon2id.deriveKeyFromPassword(
      password: pin,
      nonce: salt,
    );
  }

  /// Encrypts [plaintext] with AES-256-GCM and a unique random 96-bit nonce.
  /// Output format: [12-byte nonce][ciphertext][16-byte MAC].
  Future<Uint8List> encryptBytes(Uint8List plaintext, SecretKey key) async {
    final nonce = _aesGcm.newNonce();
    final secretBox = await _aesGcm.encrypt(
      plaintext,
      secretKey: key,
      nonce: nonce,
    );
    final builder = BytesBuilder(copy: false)
      ..add(secretBox.nonce)
      ..add(secretBox.cipherText)
      ..add(secretBox.mac.bytes);
    return builder.toBytes();
  }

  /// Decrypts and authenticates [payload] produced by [encryptBytes].
  /// Throws [SecretBoxAuthenticationError] if the key is wrong or data is tampered.
  Future<Uint8List> decryptBytes(Uint8List payload, SecretKey key) async {
    if (payload.length < nonceLength + macLength) {
      throw const FormatException('Encrypted payload is truncated or invalid.');
    }
    final nonce = payload.sublist(0, nonceLength);
    final macBytes = payload.sublist(payload.length - macLength);
    final cipherText =
        payload.sublist(nonceLength, payload.length - macLength);

    final secretBox = SecretBox(
      cipherText,
      nonce: nonce,
      mac: Mac(macBytes),
    );
    final plain = await _aesGcm.decrypt(secretBox, secretKey: key);
    return Uint8List.fromList(plain);
  }

  /// Wraps (encrypts) a 256-bit [dek] using [kek].
  Future<Uint8List> wrapKey(SecretKey dek, SecretKey kek) async {
    final dekBytes = await dek.extractBytes();
    return encryptBytes(Uint8List.fromList(dekBytes), kek);
  }

  /// Unwraps (decrypts & authenticates) a wrapped DEK using [kek].
  Future<SecretKey> unwrapKey(Uint8List wrappedDek, SecretKey kek) async {
    final dekBytes = await decryptBytes(wrappedDek, kek);
    return SecretKey(dekBytes);
  }

  /// Encrypts [source] file into [destination] atomically via temp file.
  Future<void> encryptFile(
    File source,
    File destination,
    SecretKey key,
  ) async {
    final bytes = await source.readAsBytes();
    final encrypted = await encryptBytes(bytes, key);
    await destination.parent.create(recursive: true);
    final tmp = File('${destination.path}.tmp');
    await tmp.writeAsBytes(encrypted, flush: true);
    await tmp.rename(destination.path);
  }

  /// Decrypts [source] file into memory bytes after verifying MAC integrity.
  Future<Uint8List> decryptFileToBytes(File source, SecretKey key) async {
    final encrypted = await source.readAsBytes();
    return decryptBytes(encrypted, key);
  }

  /// Decrypts [source] file and writes to [destination] atomically.
  Future<void> decryptFileToFile(
    File source,
    File destination,
    SecretKey key,
  ) async {
    final plain = await decryptFileToBytes(source, key);
    await destination.parent.create(recursive: true);
    final tmp = File('${destination.path}.tmp');
    await tmp.writeAsBytes(plain, flush: true);
    await tmp.rename(destination.path);
  }
}

final cryptoServiceProvider = Provider<CryptoService>((ref) {
  return CryptoService();
});
