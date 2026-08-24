import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Owns the sqflite connection and schema for conversations and messages.
class AppDatabase {
  AppDatabase({this.fileName = 'pocket_llm.db'});

  final String fileName;
  Database? _db;

  static const int _version = 1;

  Future<Database> get database async => _db ??= await _open();

  Future<Database> _open() async {
    return openDatabase(
      await _resolvePath(),
      version: _version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE conversations (
            id           INTEGER PRIMARY KEY AUTOINCREMENT,
            title        TEXT    NOT NULL,
            created_at   INTEGER NOT NULL,
            updated_at   INTEGER NOT NULL,
            model_id     TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE messages (
            id              INTEGER PRIMARY KEY AUTOINCREMENT,
            conversation_id INTEGER NOT NULL
                            REFERENCES conversations(id) ON DELETE CASCADE,
            role            TEXT    NOT NULL,
            content         TEXT    NOT NULL,
            thinking        TEXT,
            created_at      INTEGER NOT NULL,
            is_error        INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_messages_conversation '
          'ON messages(conversation_id, created_at)',
        );
        await db.execute(
          'CREATE INDEX idx_conversations_updated '
          'ON conversations(updated_at DESC)',
        );
      },
    );
  }

  /// Sentinels like `:memory:` and absolute paths must reach sqflite untouched;
  /// joining them onto the databases directory would silently turn an
  /// in-memory database into a shared file.
  Future<String> _resolvePath() async {
    if (fileName == inMemoryDatabasePath || p.isAbsolute(fileName)) {
      return fileName;
    }
    return p.join(await getDatabasesPath(), fileName);
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
