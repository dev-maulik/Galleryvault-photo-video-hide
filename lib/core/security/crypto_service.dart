import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cryptographic engine providing AES-256-GCM authenticated encryption,
/// Argon2id PIN key derivation, background-isolate streaming file crypto,
/// and secure random key generation.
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

  /// Magic header for chunked AES-256-GCM encrypted files (v2).
  /// Legacy v1 files have no header: [12-byte nonce][ciphertext][16-byte MAC].
  static final List<int> _v2Magic = [0x48, 0x42, 0x56, 0x32]; // "HBV2"
  static const int defaultChunkSize = 2 * 1024 * 1024; // 2 MiB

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
    final keyBytes = Uint8List.fromList(await key.extractBytes());
    return Isolate.run(() => _encryptBytesSync(plaintext, keyBytes));
  }

  /// Decrypts and authenticates [payload] produced by [encryptBytes].
  /// Throws [SecretBoxAuthenticationError] if the key is wrong or data is tampered.
  Future<Uint8List> decryptBytes(Uint8List payload, SecretKey key) async {
    final keyBytes = Uint8List.fromList(await key.extractBytes());
    return Isolate.run(() => _decryptBytesSync(payload, keyBytes));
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

  /// Encrypts [source] file into [destination] atomically on a background isolate
  /// using chunked AES-256-GCM streaming so large videos use constant memory.
  Future<void> encryptFile(
    File source,
    File destination,
    SecretKey key, {
    int chunkSize = defaultChunkSize,
  }) async {
    final keyBytes = Uint8List.fromList(await key.extractBytes());
    final srcPath = source.path;
    final dstPath = destination.path;
    await destination.parent.create(recursive: true);

    await Isolate.run(() async {
      final aes = AesGcm.with256bits();
      final secretKey = SecretKey(keyBytes);
      final inRaf = await File(srcPath).open(mode: FileMode.read);
      final tmpFile = File('$dstPath.tmp');
      final outRaf = await tmpFile.open(mode: FileMode.write);
      try {
        // Write 4-byte magic header + 4-byte chunk size
        final header = ByteData(8);
        for (var i = 0; i < 4; i++) {
          header.setUint8(i, _v2Magic[i]);
        }
        header.setUint32(4, chunkSize, Endian.big);
        await outRaf.writeFrom(header.buffer.asUint8List());

        final buffer = Uint8List(chunkSize);
        while (true) {
          final bytesRead = await inRaf.readInto(buffer);
          if (bytesRead == 0) break;

          final plainChunk = bytesRead == chunkSize
              ? buffer
              : Uint8List.sublistView(buffer, 0, bytesRead);
          final nonce = aes.newNonce();
          final box = await aes.encrypt(
            plainChunk,
            secretKey: secretKey,
            nonce: nonce,
          );

          final lenBytes = ByteData(4)
            ..setUint32(0, bytesRead, Endian.big);
          await outRaf.writeFrom(lenBytes.buffer.asUint8List());
          await outRaf.writeFrom(box.nonce);
          await outRaf.writeFrom(box.cipherText);
          await outRaf.writeFrom(box.mac.bytes);
        }
        await outRaf.flush();
      } finally {
        await inRaf.close();
        await outRaf.close();
      }
      await tmpFile.rename(dstPath);
    });
  }

  /// Decrypts [source] file into memory bytes after verifying MAC integrity.
  /// Supports both v2 chunked files and legacy v1 single-block files.
  Future<Uint8List> decryptFileToBytes(File source, SecretKey key) async {
    final keyBytes = Uint8List.fromList(await key.extractBytes());
    final srcPath = source.path;

    return Isolate.run(() async {
      final file = File(srcPath);
      final raf = await file.open(mode: FileMode.read);
      try {
        final head = await raf.read(4);
        if (_isV2Header(head)) {
          await raf.setPosition(8); // skip magic + chunkSize
          final aes = AesGcm.with256bits();
          final secretKey = SecretKey(keyBytes);
          final out = BytesBuilder(copy: false);
          final fileLen = await raf.length();

          while (await raf.position() < fileLen) {
            final lenBuf = await raf.read(4);
            if (lenBuf.length < 4) {
              throw const FormatException('Corrupt encrypted chunk header.');
            }
            final plainLen =
                ByteData.sublistView(lenBuf).getUint32(0, Endian.big);
            final chunkPayload =
                await raf.read(nonceLength + plainLen + macLength);
            if (chunkPayload.length != nonceLength + plainLen + macLength) {
              throw const FormatException('Encrypted chunk is truncated.');
            }
            final box = SecretBox(
              Uint8List.sublistView(
                chunkPayload,
                nonceLength,
                nonceLength + plainLen,
              ),
              nonce: Uint8List.sublistView(chunkPayload, 0, nonceLength),
              mac: Mac(
                Uint8List.sublistView(chunkPayload, nonceLength + plainLen),
              ),
            );
            final plain = await aes.decrypt(box, secretKey: secretKey);
            out.add(plain);
          }
          return out.toBytes();
        }
      } finally {
        await raf.close();
      }

      // Legacy v1 single-shot file
      final encrypted = await file.readAsBytes();
      return _decryptBytesSync(encrypted, keyBytes);
    });
  }

  /// Decrypts [source] file and writes to [destination] atomically on a
  /// background isolate. Supports both v2 chunked files and legacy v1 files.
  Future<void> decryptFileToFile(
    File source,
    File destination,
    SecretKey key,
  ) async {
    final keyBytes = Uint8List.fromList(await key.extractBytes());
    final srcPath = source.path;
    final dstPath = destination.path;
    await destination.parent.create(recursive: true);

    await Isolate.run(() async {
      final file = File(srcPath);
      final tmpFile = File('$dstPath.tmp');
      final raf = await file.open(mode: FileMode.read);
      var isV2 = false;
      try {
        final head = await raf.read(4);
        isV2 = _isV2Header(head);
        if (isV2) {
          await raf.setPosition(8);
          final aes = AesGcm.with256bits();
          final secretKey = SecretKey(keyBytes);
          final outRaf = await tmpFile.open(mode: FileMode.write);
          try {
            final fileLen = await raf.length();
            while (await raf.position() < fileLen) {
              final lenBuf = await raf.read(4);
              if (lenBuf.length < 4) {
                throw const FormatException('Corrupt encrypted chunk header.');
              }
              final plainLen =
                  ByteData.sublistView(lenBuf).getUint32(0, Endian.big);
              final chunkPayload =
                  await raf.read(nonceLength + plainLen + macLength);
              if (chunkPayload.length != nonceLength + plainLen + macLength) {
                throw const FormatException('Encrypted chunk is truncated.');
              }
              final box = SecretBox(
                Uint8List.sublistView(
                  chunkPayload,
                  nonceLength,
                  nonceLength + plainLen,
                ),
                nonce: Uint8List.sublistView(chunkPayload, 0, nonceLength),
                mac: Mac(
                  Uint8List.sublistView(chunkPayload, nonceLength + plainLen),
                ),
              );
              final plain = await aes.decrypt(box, secretKey: secretKey);
              await outRaf.writeFrom(plain);
            }
            await outRaf.flush();
          } finally {
            await outRaf.close();
          }
        }
      } finally {
        await raf.close();
      }

      if (!isV2) {
        final encrypted = await file.readAsBytes();
        final plain = await _decryptBytesSync(encrypted, keyBytes);
        await tmpFile.writeAsBytes(plain, flush: true);
      }

      await tmpFile.rename(dstPath);
    });
  }

  static bool _isV2Header(Uint8List head) {
    if (head.length < 4) return false;
    for (var i = 0; i < 4; i++) {
      if (head[i] != _v2Magic[i]) return false;
    }
    return true;
  }

  static Future<Uint8List> _encryptBytesSync(
    Uint8List plaintext,
    Uint8List keyBytes,
  ) async {
    final aes = AesGcm.with256bits();
    final key = SecretKey(keyBytes);
    final nonce = aes.newNonce();
    final secretBox = await aes.encrypt(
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

  static Future<Uint8List> _decryptBytesSync(
    Uint8List payload,
    Uint8List keyBytes,
  ) async {
    if (payload.length < nonceLength + macLength) {
      throw const FormatException('Encrypted payload is truncated or invalid.');
    }
    final aes = AesGcm.with256bits();
    final key = SecretKey(keyBytes);
    final nonce = payload.sublist(0, nonceLength);
    final macBytes = payload.sublist(payload.length - macLength);
    final cipherText =
        payload.sublist(nonceLength, payload.length - macLength);

    final secretBox = SecretBox(
      cipherText,
      nonce: nonce,
      mac: Mac(macBytes),
    );
    final plain = await aes.decrypt(secretBox, secretKey: key);
    return Uint8List.fromList(plain);
  }
}

final cryptoServiceProvider = Provider<CryptoService>((ref) {
  return CryptoService();
});
