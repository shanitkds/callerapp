import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// One call event waiting to be sent: `start`, `answer` or `end`.
class OutboxItem {
  const OutboxItem({
    this.id,
    required this.userId,
    required this.callId,
    required this.kind,
    required this.payload,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
  });

  final int? id;

  /// Only this user's session may send it.
  final int userId;
  final String callId;
  final String kind;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int attempts;
  final String? lastError;
}

/// Call events not yet accepted by the server, sent in the order they
/// happened. The backend ignores repeats of the same `unique_call_id`, so
/// resending after a lost reply is safe.
abstract interface class CallEventOutbox {
  Future<void> add(OutboxItem item);

  /// Oldest first.
  Future<List<OutboxItem>> pending({int limit = 50});
  Future<void> remove(int id);
  Future<void> markFailed(int id, String error);
  Future<int> count();

  /// Removes everything. Not used at logout: unsent events are kept per
  /// user instead (see `AppServices.stopMonitoring`).
  Future<void> clear();
}

/// [CallEventOutbox] in SQLite, shared by the app and the background
/// monitor (same file, same process).
class SqfliteCallEventOutbox implements CallEventOutbox {
  SqfliteCallEventOutbox({this.fileName = 'call_events.db'});

  final String fileName;
  Future<Database>? _db;

  static const _table = 'outbox';

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), fileName);
    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) => db.execute('''
        CREATE TABLE $_table (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL,
          call_id TEXT NOT NULL,
          kind TEXT NOT NULL,
          payload TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          attempts INTEGER NOT NULL DEFAULT 0,
          last_error TEXT
        )
      '''),
    );
  }

  @override
  Future<void> add(OutboxItem item) async {
    final db = await _database;
    await db.insert(_table, {
      'user_id': item.userId,
      'call_id': item.callId,
      'kind': item.kind,
      'payload': jsonEncode(item.payload),
      'created_at': item.createdAt.millisecondsSinceEpoch,
    });
  }

  @override
  Future<List<OutboxItem>> pending({int limit = 50}) async {
    final db = await _database;
    final rows = await db.query(_table, orderBy: 'id ASC', limit: limit);
    return [
      for (final row in rows)
        OutboxItem(
          id: row['id'] as int,
          userId: row['user_id'] as int,
          callId: row['call_id'] as String,
          kind: row['kind'] as String,
          payload: jsonDecode(row['payload'] as String) as Map<String, dynamic>,
          createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
          attempts: row['attempts'] as int,
          lastError: row['last_error'] as String?,
        ),
    ];
  }

  @override
  Future<void> remove(int id) async {
    final db = await _database;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> markFailed(int id, String error) async {
    final db = await _database;
    await db.rawUpdate('UPDATE $_table SET attempts = attempts + 1, last_error = ? WHERE id = ?', [error, id]);
  }

  @override
  Future<int> count() async {
    final db = await _database;
    return Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $_table')) ?? 0;
  }

  @override
  Future<void> clear() async {
    final db = await _database;
    await db.delete(_table);
  }
}
