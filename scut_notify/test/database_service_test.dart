import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:scut_notify/services/database_service.dart';
import 'package:scut_notify/models/news_item.dart';

void main() {
  late DatabaseService dbService;

  setUpAll(() {
    // 使用 sqflite_common_ffi 在桌面环境测试
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    dbService = DatabaseService();
  });

  tearDown(() async {
    final db = await dbService.database;
    await db.delete('news');
  });

  test('insertNewsBatch 应正确插入新数据', () async {
    final items = [
      NewsItem(
        id: '001',
        title: '测试通知',
        link: 'https://example.com/001',
        date: '2026-07-28',
        createdAt: DateTime.now().toIso8601String(),
      ),
      NewsItem(
        id: '002',
        title: '测试通知2',
        link: 'https://example.com/002',
        date: '2026-07-27',
        createdAt: DateTime.now().toIso8601String(),
      ),
    ];

    final count = await dbService.insertNewsBatch(items);
    expect(count, 2);
  });

  test('insertNewsBatch 忽略重复 id', () async {
    final items = [
      NewsItem(
        id: '001',
        title: '测试通知',
        link: 'https://example.com/001',
        createdAt: DateTime.now().toIso8601String(),
      ),
    ];

    await dbService.insertNewsBatch(items);
    final count = await dbService.insertNewsBatch(items);
    expect(count, 0);
  });

  test('getNewIds 应正确返回新 id', () async {
    final items = [
      NewsItem(
        id: '001',
        title: '已有',
        link: 'https://example.com/001',
        createdAt: DateTime.now().toIso8601String(),
      ),
    ];
    await dbService.insertNewsBatch(items);

    final newIds = await dbService.getNewIds(['001', '002', '003']);
    expect(newIds, containsAll(['002', '003']));
    expect(newIds, isNot(contains('001')));
  });

  test('markAsRead 应正确标记已读', () async {
    final items = [
      NewsItem(
        id: '001',
        title: '测试',
        link: 'https://example.com/001',
        createdAt: DateTime.now().toIso8601String(),
      ),
    ];
    await dbService.insertNewsBatch(items);

    await dbService.markAsRead('001');
    final unread = await dbService.getUnreadNews();
    expect(unread, isEmpty);
  });

  test('getAllNews 应返回按时间降序排列的新闻', () async {
    final now = DateTime.now();
    final items = [
      NewsItem(
        id: '001',
        title: '旧新闻',
        link: 'https://example.com/001',
        date: '2026-07-26',
        createdAt: now.subtract(const Duration(days: 2)).toIso8601String(),
      ),
      NewsItem(
        id: '002',
        title: '新新闻',
        link: 'https://example.com/002',
        date: '2026-07-28',
        createdAt: now.toIso8601String(),
      ),
    ];
    await dbService.insertNewsBatch(items);

    final all = await dbService.getAllNews();
    expect(all.length, 2);
    expect(all.first.id, '002');
  });
}
