import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../constants/app_constants.dart';

/// Local SQLite database manager with versioned migrations and indexing.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    _database = await _open();
    return _database!;
  }

  Future<Database> _open() async {
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, AppConstants.databaseName);

    return openDatabase(
      dbPath,
      version: AppConstants.databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE user_security (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pin_salt TEXT NOT NULL,
        encrypted_key_metadata TEXT NOT NULL,
        biometric_enabled INTEGER NOT NULL DEFAULT 0,
        auto_lock_duration INTEGER NOT NULL DEFAULT 60,
        screenshot_protection INTEGER NOT NULL DEFAULT 1,
        face_down_lock INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE albums (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        cover_media_id TEXT,
        is_private INTEGER NOT NULL DEFAULT 1,
        is_locked INTEGER NOT NULL DEFAULT 0,
        is_favourite INTEGER NOT NULL DEFAULT 0,
        pin_metadata TEXT,
        vault_scope TEXT NOT NULL DEFAULT 'primary',
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE media_items (
        id TEXT PRIMARY KEY,
        original_name TEXT NOT NULL,
        encrypted_path TEXT NOT NULL,
        mime_type TEXT NOT NULL,
        file_size INTEGER NOT NULL,
        media_type TEXT NOT NULL,
        album_id TEXT,
        thumbnail_path TEXT,
        is_favourite INTEGER NOT NULL DEFAULT 0,
        vault_scope TEXT NOT NULL DEFAULT 'primary',
        created_at INTEGER NOT NULL,
        modified_at INTEGER NOT NULL,
        FOREIGN KEY (album_id) REFERENCES albums (id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE trash_items (
        id TEXT PRIMARY KEY,
        original_media_id TEXT NOT NULL,
        original_name TEXT NOT NULL,
        encrypted_path TEXT NOT NULL,
        thumbnail_path TEXT,
        mime_type TEXT NOT NULL,
        file_size INTEGER NOT NULL,
        media_type TEXT NOT NULL,
        vault_scope TEXT NOT NULL DEFAULT 'primary',
        deleted_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE security_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        event_type TEXT NOT NULL,
        attempt_timestamp INTEGER NOT NULL,
        attempt_count INTEGER NOT NULL DEFAULT 1,
        intruder_photo_path TEXT,
        details TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE decoy_vault (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pin_salt TEXT NOT NULL,
        encrypted_credential_metadata TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    // Indexes for fast filtering, sorting, and scope isolation
    await db.execute(
      'CREATE INDEX idx_media_scope_type ON media_items (vault_scope, media_type)',
    );
    await db.execute(
      'CREATE INDEX idx_media_album ON media_items (album_id)',
    );
    await db.execute(
      'CREATE INDEX idx_media_favourite ON media_items (is_favourite)',
    );
    await db.execute(
      'CREATE INDEX idx_media_created ON media_items (created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_trash_expires ON trash_items (expires_at)',
    );
    await db.execute(
      'CREATE INDEX idx_security_logs_ts ON security_logs (attempt_timestamp DESC)',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Future schema migrations will be handled incrementally by version number.
  }

  Future<void> close() async {
    final db = _database;
    if (db != null && db.isOpen) {
      await db.close();
      _database = null;
    }
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase.instance;
});
