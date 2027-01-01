enum VaultMediaType {
  photo('photo'),
  video('video'),
  document('document'),
  audio('audio');

  const VaultMediaType(this.dbValue);
  final String dbValue;

  static VaultMediaType fromDb(String value) {
    return VaultMediaType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => VaultMediaType.document,
    );
  }
}

class VaultMediaItem {
  const VaultMediaItem({
    required this.id,
    required this.originalName,
    required this.encryptedPath,
    required this.mimeType,
    required this.fileSize,
    required this.mediaType,
    this.albumId,
    this.thumbnailPath,
    this.isFavourite = false,
    this.vaultScope = 'primary',
    required this.createdAt,
    required this.modifiedAt,
  });

  final String id;
  final String originalName;
  final String encryptedPath;
  final String mimeType;
  final int fileSize;
  final VaultMediaType mediaType;
  final String? albumId;
  final String? thumbnailPath;
  final bool isFavourite;
  final String vaultScope;
  final int createdAt;
  final int modifiedAt;

  factory VaultMediaItem.fromMap(Map<String, Object?> map) {
    return VaultMediaItem(
      id: map['id'] as String,
      originalName: map['original_name'] as String,
      encryptedPath: map['encrypted_path'] as String,
      mimeType: map['mime_type'] as String,
      fileSize: map['file_size'] as int,
      mediaType: VaultMediaType.fromDb(map['media_type'] as String),
      albumId: map['album_id'] as String?,
      thumbnailPath: map['thumbnail_path'] as String?,
      isFavourite: (map['is_favourite'] as int? ?? 0) == 1,
      vaultScope: map['vault_scope'] as String? ?? 'primary',
      createdAt: map['created_at'] as int,
      modifiedAt: map['modified_at'] as int,
    );
  }
}

class VaultAlbum {
  const VaultAlbum({
    required this.id,
    required this.name,
    this.coverMediaId,
    this.isLocked = false,
    this.isFavourite = false,
    this.pinMetadata,
    this.vaultScope = 'primary',
    required this.createdAt,
  });

  final String id;
  final String name;
  final String? coverMediaId;
  final bool isLocked;
  final bool isFavourite;
  final String? pinMetadata;
  final String vaultScope;
  final int createdAt;

  factory VaultAlbum.fromMap(Map<String, Object?> map) {
    return VaultAlbum(
      id: map['id'] as String,
      name: map['name'] as String,
      coverMediaId: map['cover_media_id'] as String?,
      isLocked: (map['is_locked'] as int? ?? 0) == 1,
      isFavourite: (map['is_favourite'] as int? ?? 0) == 1,
      pinMetadata: map['pin_metadata'] as String?,
      vaultScope: map['vault_scope'] as String? ?? 'primary',
      createdAt: map['created_at'] as int,
    );
  }
}

class TrashItemModel {
  const TrashItemModel({
    required this.id,
    required this.originalMediaId,
    required this.originalName,
    required this.encryptedPath,
    this.thumbnailPath,
    required this.mimeType,
    required this.fileSize,
    required this.mediaType,
    required this.vaultScope,
    required this.deletedAt,
    required this.expiresAt,
  });

  final String id;
  final String originalMediaId;
  final String originalName;
  final String encryptedPath;
  final String? thumbnailPath;
  final String mimeType;
  final int fileSize;
  final VaultMediaType mediaType;
  final String vaultScope;
  final int deletedAt;
  final int expiresAt;

  int get remainingDays {
    final diff = DateTime.fromMillisecondsSinceEpoch(expiresAt)
        .difference(DateTime.now())
        .inDays;
    return diff < 0 ? 0 : diff;
  }

  factory TrashItemModel.fromMap(Map<String, Object?> map) {
    return TrashItemModel(
      id: map['id'] as String,
      originalMediaId: map['original_media_id'] as String,
      originalName: map['original_name'] as String,
      encryptedPath: map['encrypted_path'] as String,
      thumbnailPath: map['thumbnail_path'] as String?,
      mimeType: map['mime_type'] as String,
      fileSize: map['file_size'] as int,
      mediaType: VaultMediaType.fromDb(map['media_type'] as String),
      vaultScope: map['vault_scope'] as String? ?? 'primary',
      deletedAt: map['deleted_at'] as int,
      expiresAt: map['expires_at'] as int,
    );
  }
}

class SecurityLogModel {
  const SecurityLogModel({
    required this.id,
    required this.eventType,
    required this.attemptTimestamp,
    required this.attemptCount,
    this.intruderPhotoPath,
    this.details,
  });

  final int id;
  final String eventType;
  final int attemptTimestamp;
  final int attemptCount;
  final String? intruderPhotoPath;
  final String? details;

  factory SecurityLogModel.fromMap(Map<String, Object?> map) {
    return SecurityLogModel(
      id: map['id'] as int,
      eventType: map['event_type'] as String,
      attemptTimestamp: map['attempt_timestamp'] as int,
      attemptCount: map['attempt_count'] as int? ?? 1,
      intruderPhotoPath: map['intruder_photo_path'] as String?,
      details: map['details'] as String?,
    );
  }
}
