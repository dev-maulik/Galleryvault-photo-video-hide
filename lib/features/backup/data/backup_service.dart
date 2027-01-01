import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/security/crypto_service.dart';
import '../../authentication/data/auth_repository.dart';
import '../../vault/data/vault_repository.dart';

class BackupInfo {
  const BackupInfo({
    required this.filePath,
    required this.fileName,
    required this.sizeBytes,
    required this.createdAt,
  });

  final String filePath;
  final String fileName;
  final int sizeBytes;
  final DateTime createdAt;
}

/// Local encrypted backup & restore service.
/// Exports vaulted media & metadata into a single passphrase-encrypted `.hiddenbox` file.
class BackupService {
  BackupService(this._db, this._crypto, this._vaultRepo);

  final AppDatabase _db;
  final CryptoService _crypto;
  final VaultRepository _vaultRepo;
  static const int _formatVersion = 1;

  Future<Directory> _backupDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, AppConstants.backupExportsDir));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<List<BackupInfo>> listLocalBackups() async {
    final dir = await _backupDir();
    final entities = await dir.list().toList();
    final backups = <BackupInfo>[];
    for (final entity in entities) {
      if (entity is File && entity.path.endsWith('.hiddenbox')) {
        final stat = await entity.stat();
        backups.add(
          BackupInfo(
            filePath: entity.path,
            fileName: p.basename(entity.path),
            sizeBytes: stat.size,
            createdAt: stat.modified,
          ),
        );
      }
    }
    backups.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return backups;
  }

  /// Exports all items in [scope] into an authenticated encrypted `.hiddenbox` archive.
  /// Plaintext media bytes are re-encrypted under a backup key derived from [passphrase].
  Future<BackupInfo> exportEncryptedBackup({
    required VaultScope scope,
    required SecretKey activeDek,
    required String passphrase,
  }) async {
    if (passphrase.length < 6) {
      throw ArgumentError('Backup passphrase must be at least 6 characters.');
    }

    final items = await _vaultRepo.fetchMedia(scope);
    final albums = await _vaultRepo.fetchAlbums(scope);

    final serializedItems = <Map<String, dynamic>>[];
    for (final item in items) {
      final plainBytes = await _vaultRepo.decryptMediaBytes(item, activeDek);
      serializedItems.add({
        'id': item.id,
        'original_name': item.originalName,
        'mime_type': item.mimeType,
        'file_size': item.fileSize,
        'media_type': item.mediaType.dbValue,
        'album_id': item.albumId,
        'is_favourite': item.isFavourite ? 1 : 0,
        'created_at': item.createdAt,
        'modified_at': item.modifiedAt,
        'data_b64': base64Encode(plainBytes),
      });
    }

    final payloadJson = jsonEncode({
      'version': _formatVersion,
      'scope': scope.name,
      'exported_at': DateTime.now().millisecondsSinceEpoch,
      'albums': albums
          .map((a) => {
                'id': a.id,
                'name': a.name,
                'created_at': a.createdAt,
              })
          .toList(),
      'items': serializedItems,
    });

    final salt = await _crypto.generateRandomBytes(16);
    final backupKey = await _crypto.deriveKeyFromPin(
      pin: passphrase,
      salt: salt,
    );
    final encryptedBody = await _crypto.encryptBytes(
      Uint8List.fromList(utf8.encode(payloadJson)),
      backupKey,
    );

    final envelope = jsonEncode({
      'magic': 'HIDDENBOX_BACKUP',
      'v': _formatVersion,
      'salt': base64Encode(salt),
      'payload': base64Encode(encryptedBody),
    });

    final dir = await _backupDir();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final outFile = File(p.join(dir.path, 'vault_${scope.name}_$ts.hiddenbox'));
    await outFile.writeAsString(envelope, flush: true);
    final stat = await outFile.stat();

    return BackupInfo(
      filePath: outFile.path,
      fileName: p.basename(outFile.path),
      sizeBytes: stat.size,
      createdAt: stat.modified,
    );
  }

  /// Validates and restores an encrypted `.hiddenbox` archive into [targetScope].
  Future<int> restoreEncryptedBackup({
    required File backupFile,
    required String passphrase,
    required VaultScope targetScope,
    required SecretKey targetDek,
  }) async {
    final raw = await backupFile.readAsString();
    final envelope = jsonDecode(raw) as Map<String, dynamic>;
    if (envelope['magic'] != 'HIDDENBOX_BACKUP') {
      throw const FormatException('Invalid HiddenBox backup file.');
    }

    final salt = base64Decode(envelope['salt'] as String);
    final encryptedPayload =
        Uint8List.fromList(base64Decode(envelope['payload'] as String));

    final backupKey = await _crypto.deriveKeyFromPin(
      pin: passphrase,
      salt: salt,
    );
    // Throws SecretBoxAuthenticationError if passphrase is wrong or file is tampered
    final plainJsonBytes =
        await _crypto.decryptBytes(encryptedPayload, backupKey);
    final data =
        jsonDecode(utf8.decode(plainJsonBytes)) as Map<String, dynamic>;

    final db = await _db.database;
    final baseDir = await getApplicationDocumentsDirectory();
    final mediaDirName = targetScope == VaultScope.primary
        ? AppConstants.vaultMediaDir
        : AppConstants.decoyMediaDir;
    final mediaDir = Directory(p.join(baseDir.path, mediaDirName));
    if (!await mediaDir.exists()) await mediaDir.create(recursive: true);

    final items = (data['items'] as List<dynamic>? ?? const []);
    var restoredCount = 0;

    for (final rawItem in items) {
      final map = rawItem as Map<String, dynamic>;
      final newId = const Uuid().v4();
      final bytes = Uint8List.fromList(
        base64Decode(map['data_b64'] as String),
      );
      final encBytes = await _crypto.encryptBytes(bytes, targetDek);
      final destFile = File(p.join(mediaDir.path, '$newId.enc'));
      await destFile.writeAsBytes(encBytes, flush: true);

      await db.insert('media_items', {
        'id': newId,
        'original_name': map['original_name'] as String,
        'encrypted_path': destFile.path,
        'mime_type': map['mime_type'] as String,
        'file_size': map['file_size'] as int,
        'media_type': map['media_type'] as String,
        'album_id': null,
        'thumbnail_path': null,
        'is_favourite': map['is_favourite'] as int? ?? 0,
        'vault_scope': targetScope.name,
        'created_at': map['created_at'] as int,
        'modified_at': DateTime.now().millisecondsSinceEpoch,
      });
      restoredCount++;
    }

    return restoredCount;
  }
}

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    ref.watch(appDatabaseProvider),
    ref.watch(cryptoServiceProvider),
    ref.watch(vaultRepositoryProvider),
  );
});
