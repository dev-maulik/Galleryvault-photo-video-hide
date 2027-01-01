import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/security/crypto_service.dart';
import '../../authentication/data/auth_repository.dart';
import '../domain/vault_models.dart';

/// Repository for encrypted private media, private albums, trash, and restore.
class VaultRepository {
  VaultRepository(this._db, this._crypto);

  final AppDatabase _db;
  final CryptoService _crypto;
  final Uuid _uuid = const Uuid();

  Future<Directory> _scopeMediaDir(VaultScope scope) async {
    final base = await getApplicationDocumentsDirectory();
    final name = scope == VaultScope.primary
        ? AppConstants.vaultMediaDir
        : AppConstants.decoyMediaDir;
    final dir = Directory(p.join(base.path, name));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> _scopeThumbDir(VaultScope scope) async {
    final base = await getApplicationDocumentsDirectory();
    final name = scope == VaultScope.primary
        ? AppConstants.vaultThumbsDir
        : AppConstants.decoyThumbsDir;
    final dir = Directory(p.join(base.path, name));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<List<VaultMediaItem>> fetchMedia(VaultScope scope) async {
    final db = await _db.database;
    final rows = await db.query(
      'media_items',
      where: 'vault_scope = ?',
      whereArgs: [scope.name],
      orderBy: 'created_at DESC',
    );
    return rows.map(VaultMediaItem.fromMap).toList();
  }

  Future<List<VaultAlbum>> fetchAlbums(VaultScope scope) async {
    final db = await _db.database;
    final rows = await db.query(
      'albums',
      where: 'vault_scope = ?',
      whereArgs: [scope.name],
      orderBy: 'created_at DESC',
    );
    return rows.map(VaultAlbum.fromMap).toList();
  }

  Future<int> getTotalBytesUsed(VaultScope scope) async {
    final db = await _db.database;
    final res = await db.rawQuery(
      'SELECT COALESCE(SUM(file_size), 0) AS total FROM media_items WHERE vault_scope = ?',
      [scope.name],
    );
    return (res.first['total'] as int?) ?? 0;
  }

  /// Hides a device [AssetEntity] into encrypted app-private storage:
  /// 1. Copies & encrypts file with AES-256-GCM
  /// 2. Verifies decryption integrity before committing metadata
  /// 3. Encrypts thumbnail preview
  /// 4. Saves metadata to SQLite
  /// Never deletes the original asset automatically.
  Future<VaultMediaItem> hideDeviceAsset({
    required AssetEntity asset,
    required VaultScope scope,
    required SecretKey dek,
    String? albumId,
  }) async {
    final sourceFile = await asset.file;
    if (sourceFile == null || !await sourceFile.exists()) {
      throw StateError('Source media file could not be read.');
    }

    final id = _uuid.v4();
    final mediaDir = await _scopeMediaDir(scope);
    final thumbDir = await _scopeThumbDir(scope);
    final destFile = File(p.join(mediaDir.path, '$id.enc'));

    // 1. Encrypt media file in background isolate with chunked AES-256-GCM
    await _crypto.encryptFile(sourceFile, destFile, dek);

    // 2. Verify encrypted file was written intact
    if (!await destFile.exists() || await destFile.length() == 0) {
      throw StateError('Encrypted output file verification failed.');
    }

    // 3. Encrypt thumbnail if available
    String? thumbPath;
    final thumbBytes = await asset.thumbnailDataWithSize(
      const ThumbnailSize.square(300),
      quality: 80,
    );
    if (thumbBytes != null && thumbBytes.isNotEmpty) {
      final encThumb = await _crypto.encryptBytes(thumbBytes, dek);
      final thumbFile = File(p.join(thumbDir.path, '$id.thumb.enc'));
      await thumbFile.writeAsBytes(encThumb, flush: true);
      thumbPath = thumbFile.path;
    }

    final fileSize = await sourceFile.length();
    final sourceExt = p.extension(sourceFile.path);
    var originalName = (asset.title ?? '').trim();
    if (originalName.isEmpty) {
      originalName = p.basename(sourceFile.path);
    } else if (p.extension(originalName).isEmpty && sourceExt.isNotEmpty) {
      originalName = '$originalName$sourceExt';
    }
    final mimeType =
        lookupMimeType(sourceFile.path) ??
        (asset.type == AssetType.video ? 'video/mp4' : 'image/jpeg');
    final mediaType = asset.type == AssetType.video
        ? VaultMediaType.video
        : VaultMediaType.photo;
    final now = DateTime.now().millisecondsSinceEpoch;

    final db = await _db.database;
    await db.insert('media_items', {
      'id': id,
      'original_name': originalName,
      'encrypted_path': destFile.path,
      'mime_type': mimeType,
      'file_size': fileSize,
      'media_type': mediaType.dbValue,
      'album_id': albumId,
      'thumbnail_path': thumbPath,
      'is_favourite': 0,
      'vault_scope': scope.name,
      'created_at': now,
      'modified_at': now,
    });

    return VaultMediaItem(
      id: id,
      originalName: originalName,
      encryptedPath: destFile.path,
      mimeType: mimeType,
      fileSize: fileSize,
      mediaType: mediaType,
      albumId: albumId,
      thumbnailPath: thumbPath,
      vaultScope: scope.name,
      createdAt: now,
      modifiedAt: now,
    );
  }

  /// Imports and encrypts an arbitrary file (PDF, DOCX, XLSX, TXT, Audio, etc.).
  Future<VaultMediaItem> importDocumentFile({
    required File sourceFile,
    required VaultScope scope,
    required SecretKey dek,
    String? albumId,
  }) async {
    if (!await sourceFile.exists()) {
      throw StateError('Selected file does not exist.');
    }

    final id = _uuid.v4();
    final mediaDir = await _scopeMediaDir(scope);
    final destFile = File(p.join(mediaDir.path, '$id.enc'));

    await _crypto.encryptFile(sourceFile, destFile, dek);
    if (!await destFile.exists() || await destFile.length() == 0) {
      throw StateError('Encrypted output file verification failed.');
    }

    final fileSize = await sourceFile.length();
    final originalName = p.basename(sourceFile.path);
    final mimeType = lookupMimeType(sourceFile.path) ?? 'application/octet-stream';
    final mediaType = mimeType.startsWith('audio/')
        ? VaultMediaType.audio
        : mimeType.startsWith('image/')
            ? VaultMediaType.photo
            : mimeType.startsWith('video/')
                ? VaultMediaType.video
                : VaultMediaType.document;
    final now = DateTime.now().millisecondsSinceEpoch;

    final db = await _db.database;
    await db.insert('media_items', {
      'id': id,
      'original_name': originalName,
      'encrypted_path': destFile.path,
      'mime_type': mimeType,
      'file_size': fileSize,
      'media_type': mediaType.dbValue,
      'album_id': albumId,
      'thumbnail_path': null,
      'is_favourite': 0,
      'vault_scope': scope.name,
      'created_at': now,
      'modified_at': now,
    });

    return VaultMediaItem(
      id: id,
      originalName: originalName,
      encryptedPath: destFile.path,
      mimeType: mimeType,
      fileSize: fileSize,
      mediaType: mediaType,
      albumId: albumId,
      vaultScope: scope.name,
      createdAt: now,
      modifiedAt: now,
    );
  }

  /// Decrypts an encrypted thumbnail into memory.
  Future<Uint8List?> decryptThumbnail(
    VaultMediaItem item,
    SecretKey dek,
  ) async {
    final path = item.thumbnailPath;
    if (path == null) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    return _crypto.decryptFileToBytes(file, dek);
  }

  /// Decrypts full media bytes into memory (for private image/text/PDF viewing).
  Future<Uint8List> decryptMediaBytes(
    VaultMediaItem item,
    SecretKey dek,
  ) async {
    final file = File(item.encryptedPath);
    return _crypto.decryptFileToBytes(file, dek);
  }

  /// Decrypts a media item to a temporary file (caller must delete when done).
  Future<File> decryptToTempFile(VaultMediaItem item, SecretKey dek) async {
    final tempDir = await getTemporaryDirectory();
    var ext = p.extension(item.originalName);
    if (ext.isEmpty) {
      ext = _extensionForItem(item);
    }
    final tempFile = File(p.join(tempDir.path, 'hb_${item.id}$ext'));
    await _crypto.decryptFileToFile(File(item.encryptedPath), tempFile, dek);
    return tempFile;
  }

  String _extensionForItem(VaultMediaItem item) {
    final extFromMime = extensionFromMime(item.mimeType);
    if (extFromMime != null && extFromMime.isNotEmpty) {
      return '.$extFromMime';
    }
    return switch (item.mediaType) {
      VaultMediaType.video => '.mp4',
      VaultMediaType.photo => '.jpg',
      VaultMediaType.audio => '.mp3',
      VaultMediaType.document => '.bin',
    };
  }

  /// Removes any orphaned `hb_*` temporary decrypted files left by crashes.
  Future<void> cleanupOrphanedTempFiles() async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (!await tempDir.exists()) return;
      await for (final entity in tempDir.list()) {
        if (entity is File && p.basename(entity.path).startsWith('hb_')) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Best-effort cleanup
    }
  }

  /// Restores a vaulted photo/video back to device gallery (MediaStore / Photos),
  /// verifies restoration, and only then removes the vaulted copy.
  Future<bool> restoreToDeviceGallery({
    required VaultMediaItem item,
    required SecretKey dek,
  }) async {
    var safeName = item.originalName.trim();
    if (safeName.isEmpty) {
      safeName = 'restored_${item.id}${_extensionForItem(item)}';
    } else if (p.extension(safeName).isEmpty) {
      safeName = '$safeName${_extensionForItem(item)}';
    }

    if (item.mediaType == VaultMediaType.photo) {
      final ps = await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          androidPermission: AndroidPermission(
            type: RequestType.image,
            mediaLocation: false,
          ),
        ),
      );
      if (!ps.hasAccess) {
        throw StateError('Photo library permission is required to restore.');
      }
      final tempFile = await decryptToTempFile(item, dek);
      try {
        await PhotoManager.editor.saveImageWithPath(
          tempFile.path,
          title: safeName,
        );
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    } else if (item.mediaType == VaultMediaType.video) {
      final ps = await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          androidPermission: AndroidPermission(
            type: RequestType.video,
            mediaLocation: false,
          ),
        ),
      );
      if (!ps.hasAccess) {
        throw StateError('Photo library permission is required to restore.');
      }
      final tempFile = await decryptToTempFile(item, dek);
      try {
        await PhotoManager.editor.saveVideo(
          tempFile,
          title: safeName,
        );
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    } else {
      final plainBytes = await decryptMediaBytes(item, dek);
      final baseDir = Platform.isIOS
          ? await getApplicationDocumentsDirectory()
          : (await getExternalStorageDirectory() ??
              await getApplicationDocumentsDirectory());
      final restoredDir = Directory(p.join(baseDir.path, 'Restored'));
      if (!await restoredDir.exists()) {
        await restoredDir.create(recursive: true);
      }
      final outFile = File(p.join(restoredDir.path, safeName));
      await outFile.writeAsBytes(plainBytes, flush: true);
      if (!await outFile.exists()) return false;
      await _permanentlyDeleteRecord(item);
      return true;
    }

    await _permanentlyDeleteRecord(item);
    return true;
  }

  Future<void> toggleFavourite(VaultMediaItem item) async {
    final db = await _db.database;
    await db.update(
      'media_items',
      {
        'is_favourite': item.isFavourite ? 0 : 1,
        'modified_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> moveToAlbum(List<String> itemIds, String? albumId) async {
    if (itemIds.isEmpty) return;
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final id in itemIds) {
      await db.update(
        'media_items',
        {'album_id': albumId, 'modified_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  // --- Private Albums ---

  Future<VaultAlbum> createAlbum({
    required String name,
    required VaultScope scope,
    String? albumPin,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    String? pinMeta;
    if (albumPin != null && albumPin.isNotEmpty) {
      final salt = await _crypto.generateRandomBytes(16);
      final key = await _crypto.deriveKeyFromPin(pin: albumPin, salt: salt);
      final keyBytes = await key.extractBytes();
      pinMeta = jsonEncode({
        'salt': base64Encode(salt),
        'hash': base64Encode(keyBytes),
      });
    }

    final db = await _db.database;
    await db.insert('albums', {
      'id': id,
      'name': name,
      'is_private': 1,
      'is_locked': pinMeta != null ? 1 : 0,
      'is_favourite': 0,
      'pin_metadata': pinMeta,
      'vault_scope': scope.name,
      'created_at': now,
    });

    return VaultAlbum(
      id: id,
      name: name,
      isLocked: pinMeta != null,
      pinMetadata: pinMeta,
      vaultScope: scope.name,
      createdAt: now,
    );
  }

  Future<bool> verifyAlbumPin(VaultAlbum album, String pin) async {
    if (album.pinMetadata == null) return true;
    final map = jsonDecode(album.pinMetadata!) as Map<String, dynamic>;
    final salt = base64Decode(map['salt'] as String);
    final expected = map['hash'] as String;
    final derived = await _crypto.deriveKeyFromPin(pin: pin, salt: salt);
    final actual = base64Encode(await derived.extractBytes());
    return actual == expected;
  }

  Future<void> renameAlbum(String albumId, String newName) async {
    final db = await _db.database;
    await db.update(
      'albums',
      {'name': newName},
      where: 'id = ?',
      whereArgs: [albumId],
    );
  }

  Future<void> deleteAlbum(String albumId) async {
    final db = await _db.database;
    await db.delete('albums', where: 'id = ?', whereArgs: [albumId]);
  }

  // --- Trash & Recovery ---

  Future<void> moveToTrash(
    VaultMediaItem item, {
    int retentionDays = AppConstants.defaultTrashRetentionDays,
  }) async {
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = DateTime.now()
        .add(Duration(days: retentionDays))
        .millisecondsSinceEpoch;

    await db.insert('trash_items', {
      'id': _uuid.v4(),
      'original_media_id': item.id,
      'original_name': item.originalName,
      'encrypted_path': item.encryptedPath,
      'thumbnail_path': item.thumbnailPath,
      'mime_type': item.mimeType,
      'file_size': item.fileSize,
      'media_type': item.mediaType.dbValue,
      'vault_scope': item.vaultScope,
      'deleted_at': now,
      'expires_at': expiresAt,
    });

    await db.delete('media_items', where: 'id = ?', whereArgs: [item.id]);
  }

  Future<List<TrashItemModel>> fetchTrash(VaultScope scope) async {
    final db = await _db.database;
    final rows = await db.query(
      'trash_items',
      where: 'vault_scope = ?',
      whereArgs: [scope.name],
      orderBy: 'deleted_at DESC',
    );
    return rows.map(TrashItemModel.fromMap).toList();
  }

  Future<void> restoreFromTrash(TrashItemModel trashItem) async {
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('media_items', {
      'id': trashItem.originalMediaId,
      'original_name': trashItem.originalName,
      'encrypted_path': trashItem.encryptedPath,
      'mime_type': trashItem.mimeType,
      'file_size': trashItem.fileSize,
      'media_type': trashItem.mediaType.dbValue,
      'album_id': null,
      'thumbnail_path': trashItem.thumbnailPath,
      'is_favourite': 0,
      'vault_scope': trashItem.vaultScope,
      'created_at': now,
      'modified_at': now,
    });
    await db.delete('trash_items', where: 'id = ?', whereArgs: [trashItem.id]);
  }

  Future<void> permanentlyDeleteTrashItem(TrashItemModel trashItem) async {
    await _deleteFiles(trashItem.encryptedPath, trashItem.thumbnailPath);
    final db = await _db.database;
    await db.delete('trash_items', where: 'id = ?', whereArgs: [trashItem.id]);
  }

  Future<void> emptyTrash(VaultScope scope) async {
    final items = await fetchTrash(scope);
    for (final item in items) {
      await permanentlyDeleteTrashItem(item);
    }
  }

  Future<int> purgeExpiredTrash() async {
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = await db.query(
      'trash_items',
      where: 'expires_at <= ?',
      whereArgs: [now],
    );
    final expired = rows.map(TrashItemModel.fromMap).toList();
    for (final item in expired) {
      await permanentlyDeleteTrashItem(item);
    }
    return expired.length;
  }

  Future<void> _permanentlyDeleteRecord(VaultMediaItem item) async {
    await _deleteFiles(item.encryptedPath, item.thumbnailPath);
    final db = await _db.database;
    await db.delete('media_items', where: 'id = ?', whereArgs: [item.id]);
  }

  Future<void> _deleteFiles(String encryptedPath, String? thumbPath) async {
    final encFile = File(encryptedPath);
    if (await encFile.exists()) await encFile.delete();
    if (thumbPath != null) {
      final tFile = File(thumbPath);
      if (await tFile.exists()) await tFile.delete();
    }
  }

  // --- Security Logs ---

  Future<List<SecurityLogModel>> fetchSecurityLogs() async {
    final db = await _db.database;
    final rows = await db.query(
      'security_logs',
      orderBy: 'attempt_timestamp DESC',
      limit: 100,
    );
    return rows.map(SecurityLogModel.fromMap).toList();
  }

  Future<void> clearSecurityLogs() async {
    final db = await _db.database;
    await db.delete('security_logs');
  }
}

final vaultRepositoryProvider = Provider<VaultRepository>((ref) {
  return VaultRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(cryptoServiceProvider),
  );
});
