import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/news_item.dart';

/// 本地 SQLite 数据库服务
/// 单例模式，管理 news 表的 CRUD 操作
class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  Database? _database;

  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'scut_notify.db');

    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE news (
            id          TEXT PRIMARY KEY,
            title       TEXT NOT NULL,
            link        TEXT NOT NULL,
            date        TEXT,
            source      TEXT DEFAULT 'jw',
            is_read     INTEGER DEFAULT 0,
            is_notified INTEGER DEFAULT 0,
            created_at  TEXT NOT NULL
          )
        ''');
      },
    );
  }

  /// 批量插入新闻，已存在的（同 id）会被忽略
  Future<int> insertNewsBatch(List<NewsItem> items) async {
    final db = await database;
    int count = 0;
    final batch = db.batch();
    for (final item in items) {
      batch.insert('news', item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    final results = await batch.commit(noResult: false);
    for (final r in results) {
      if (r is int && r > 0) count++;
    }
    return count;
  }

  /// 获取所有新闻，按创建时间降序排列
  Future<List<NewsItem>> getAllNews({String? source}) async {
    final db = await database;
    String? whereArg;
    String? whereClause;
    if (source != null) {
      whereClause = 'source = ?';
      whereArg = source;
    }
    final maps = await db.query(
      'news',
      where: whereClause,
      whereArgs: whereArg != null ? [whereArg] : null,
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => NewsItem.fromMap(m)).toList();
  }

  /// 获取未读新闻
  Future<List<NewsItem>> getUnreadNews({String? source}) async {
    final db = await database;
    var whereClause = 'is_read = 0';
    List<dynamic>? whereArgs;

    if (source != null) {
      whereClause += ' AND source = ?';
      whereArgs = [source];
    }

    final maps = await db.query(
      'news',
      where: whereClause,
      whereArgs:
          whereArgs != null && whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => NewsItem.fromMap(m)).toList();
  }

  /// 找出给定 ID 列表中不存在于数据库的 ID（即新数据）
  Future<List<String>> getNewIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final db = await database;
    final existing = await db.query(
      'news',
      columns: ['id'],
      where: 'id IN (${ids.map((_) => '?').join(',')})',
      whereArgs: ids,
    );
    final existingIds = existing.map((m) => m['id'] as String).toSet();
    return ids.where((id) => !existingIds.contains(id)).toList();
  }

  /// 标记新闻为已读
  Future<void> markAsRead(String id) async {
    final db = await database;
    await db.update(
      'news',
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 批量标记多条新闻为已读
  Future<int> markMultipleAsRead(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final db = await database;
    final placeholders = ids.map((_) => '?').join(',');
    return db.update(
      'news',
      {'is_read': 1},
      where: 'is_read = 0 AND id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  /// 获取数据库中最新一条新闻的创建时间（用于估算上次检查时间）
  Future<String?> getLatestCreatedAt() async {
    final db = await database;
    final result = await db.query(
      'news',
      columns: ['created_at'],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (result.isEmpty) return null;
    return result.first['created_at'] as String;
  }

  /// 获取新闻总数
  Future<int> getCount({String? source}) async {
    final db = await database;
    String? whereClause;
    List<dynamic>? whereArgs;
    if (source != null) {
      whereClause = 'source = ?';
      whereArgs = [source];
    }
    final result = Sqflite.firstIntValue(await db.query(
      'news',
      columns: ['COUNT(*)'],
      where: whereClause,
      whereArgs: whereArgs,
    ));
    return result ?? 0;
  }

  /// 清空所有通知数据
  Future<int> clearAll() async {
    final db = await database;
    return db.delete('news');
  }
}
