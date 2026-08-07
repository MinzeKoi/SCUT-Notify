import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:scut_notify/models/news_item.dart';
import 'package:scut_notify/providers/news_provider.dart';
import 'package:scut_notify/services/database_service.dart';
import 'package:scut_notify/services/notification_service.dart';

/// 测试用通知平台实现：所有方法 no-op，避免插件平台未初始化
class _FakeLocalNotificationsPlatform extends FlutterLocalNotificationsPlatform {
  @override
  Future<void> show(int id, String? title, String? body, {String? payload}) async {}
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    TestWidgetsFlutterBinding.ensureInitialized();
    // 注册 no-op 通知平台，防止 LateInitializationError
    FlutterLocalNotificationsPlatform.instance = _FakeLocalNotificationsPlatform();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    final db = await DatabaseService().database;
    await db.delete('news');
  });

  NewsItem makeItem(String id) => NewsItem(
        id: id,
        title: '测试 $id',
        link: 'https://example.com/$id',
        date: '2026-08-07',
        createdAt: DateTime.now().toIso8601String(),
      );

  NewsNotifier makeNotifier({
    Future<(int, List<NewsItem>)> Function()? checkFn,
  }) {
    return NewsNotifier(
      checkFn: checkFn,
      dbService: DatabaseService(),
      notifService: NotificationService(),
    );
  }

  test('NewsNotifier 初始状态为 loading', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final state = container.read(newsProvider);
    expect(state, isA<AsyncLoading>());
    // 等待异步数据库加载完成，避免容器 dispose 后写入 state 报错
    for (int i = 0; i < 100; i++) {
      if (container.read(newsProvider) is! AsyncLoading) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });

  test('scheduledCheck 成功后会写入 last_check_time', () async {
    final notifier = makeNotifier(checkFn: () async => (1, [makeItem('001')]));
    await notifier.scheduledCheck();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('last_check_time'), isNotNull);
  });

  test('scheduledCheck 无新通知时也会写入 last_check_time', () async {
    final notifier = makeNotifier(checkFn: () async => (0, <NewsItem>[]));
    await notifier.scheduledCheck();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('last_check_time'), isNotNull);
  });

  test('refresh 防并发：并发调用时 checkFn 只执行一次', () async {
    var callCount = 0;
    final completer = Completer<(int, List<NewsItem>)>();
    final notifier = makeNotifier(checkFn: () {
      callCount++;
      return completer.future;
    });

    final first = notifier.refresh();
    final second = notifier.refresh();
    completer.complete((0, <NewsItem>[]));
    await Future.wait([first, second]);

    expect(callCount, 1);
  });

  test('refresh 异常时回退到数据库加载而非 error 状态', () async {
    final notifier = makeNotifier(
      checkFn: () async => throw Exception('模拟网络错误'),
    );

    await notifier.refresh();

    // 数据库加载成功（空库返回空列表），state 应回退为数据而非错误
    expect(notifier.state, isA<AsyncData<List<NewsItem>>>());
    expect(notifier.state, isNot(isA<AsyncError<List<NewsItem>>>()));
  });
}
