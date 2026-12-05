import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// 用 SQLite 当文档库：整张榜单序列化成 JSON 存一行。
/// 这样四种模式的复杂结构不用拆表，导入导出也天然一致。
class AppDatabase {
  AppDatabase(this.db);

  final Database db;

  static Future<AppDatabase> open() async {
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return openAt(p.join(dir.path, 'rankumi.db'));
  }

  /// 指定路径打开数据库；`:memory:` 用于测试。
  static Future<AppDatabase> openAt(String path) async {
    final db = await openDatabase(
      path,
      version: 2,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createSchema,
      onUpgrade: _upgradeSchema,
    );
    return AppDatabase(db);
  }

  static Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE boards(
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        mode TEXT NOT NULL,
        data TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE settings(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await _createTrashTable(db);
  }

  static Future<void> _upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) await _createTrashTable(db);
  }

  static Future<void> _createTrashTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS trash(
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        data TEXT NOT NULL,
        deleted_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> upsertBoard(Map<String, dynamic> json) async {
    await db.insert('boards', {
      'id': json['id'],
      'title': json['title'],
      'mode': json['mode'],
      'data': jsonEncode(json),
      'updated_at': json['updatedAt'] ?? DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// 导入新谱时拒绝覆盖同 ID 的活动谱。
  Future<void> insertBoard(Map<String, dynamic> json) async {
    await db.insert('boards', {
      'id': json['id'],
      'title': json['title'],
      'mode': json['mode'],
      'data': jsonEncode(json),
      'updated_at': json['updatedAt'] ?? DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.abort);
  }

  /// 备份的榜单与非敏感设置同事务落库，任何一项失败都整体回滚。
  Future<void> importBackupData({
    required List<Map<String, dynamic>> boards,
    required Map<String, String> settings,
  }) async {
    await db.transaction((txn) async {
      for (final entry in settings.entries) {
        await txn.insert('settings', {
          'key': entry.key,
          'value': entry.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final json in boards) {
        await txn.insert('boards', {
          'id': json['id'],
          'title': json['title'],
          'mode': json['mode'],
          'data': jsonEncode(json),
          'updated_at':
              json['updatedAt'] ?? DateTime.now().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.abort);
      }
    });
  }

  Future<List<Map<String, dynamic>>> loadBoards() async {
    final rows = await db.query('boards', orderBy: 'updated_at DESC');
    final valid = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        valid.add(jsonDecode(row['data'] as String) as Map<String, dynamic>);
      } catch (error) {
        stderr.writeln('榜单 JSON 损坏（${row['id']}）：$error');
      }
    }
    return valid;
  }

  Future<Map<String, dynamic>?> loadBoard(String id) async {
    final rows = await db.query('boards', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return jsonDecode(rows.first['data'] as String) as Map<String, dynamic>;
  }

  /// 将删除和恢复各自作为一个原子操作。
  Future<void> moveBoardToTrash(Map<String, dynamic> json) async {
    await db.transaction((txn) async {
      await txn.insert('trash', {
        'id': json['id'],
        'title': json['title'] ?? '未命名谱',
        'data': jsonEncode(json),
        'deleted_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete('boards', where: 'id = ?', whereArgs: [json['id']]);
    });
  }

  Future<void> restoreBoardFromTrash(
    Map<String, dynamic> json, {
    required String trashId,
  }) async {
    await db.transaction((txn) async {
      await txn.insert('boards', {
        'id': json['id'],
        'title': json['title'],
        'mode': json['mode'],
        'data': jsonEncode(json),
        'updated_at':
            json['updatedAt'] ?? DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.abort);
      await txn.delete('trash', where: 'id = ?', whereArgs: [trashId]);
    });
  }

  Future<void> upsertBoards(List<Map<String, dynamic>> entries) async {
    await db.transaction((txn) async {
      for (final json in entries) {
        await txn.insert('boards', {
          'id': json['id'],
          'title': json['title'],
          'mode': json['mode'],
          'data': jsonEncode(json),
          'updated_at':
              json['updatedAt'] ?? DateTime.now().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> deleteBoard(String id) async {
    await db.delete('boards', where: 'id = ?', whereArgs: [id]);
  }

  /// 删除先进回收站；真正清空由用户主动操作。
  Future<void> trashBoard(Map<String, dynamic> json) async {
    await db.insert('trash', {
      'id': json['id'],
      'title': json['title'] ?? '未命名谱',
      'data': jsonEncode(json),
      'deleted_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> loadTrashedBoards() async {
    final rows = await db.query('trash', orderBy: 'deleted_at DESC');
    final valid = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        valid.add(jsonDecode(row['data'] as String) as Map<String, dynamic>);
      } catch (error) {
        stderr.writeln('回收站记录损坏（${row['id']}）：$error');
      }
    }
    return valid;
  }

  Future<void> removeTrashedBoard(String id) async {
    await db.delete('trash', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearTrash() async {
    await db.delete('trash');
  }

  Future<void> setSetting(String key, String value) async {
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> getSetting(String key) async {
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<Map<String, String>> allSettings() async {
    final rows = await db.query('settings');
    return {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
  }

  Future<void> close() async {
    await db.close();
  }

  /// 仅用于排查：数据库文件路径。
  static Future<String> databasePath() async {
    final dir = await getApplicationSupportDirectory();
    return p.join(dir.path, 'rankumi.db');
  }

  static Future<void> deleteDatabaseFile() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'rankumi.db'));
    if (await file.exists()) {
      await file.delete();
    }
  }
}
