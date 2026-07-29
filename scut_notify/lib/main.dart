import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:workmanager/workmanager.dart';
import 'services/notification_service.dart';
import 'services/fetch_service.dart';
import 'services/database_service.dart';
import 'models/news_item.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';

/// WorkManager 后台任务唯一标识
const String _taskName = 'scut_notify_check';

/// 默认检查间隔（分钟）
const int _defaultIntervalMinutes = 60;

/// WorkManager 回调入口（必须是顶层函数）
/// 后台只做数据抓取+存储，不推送通知
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    if (taskName == _taskName) {
      try {
        final fetchService = FetchService();
        final dbService = DatabaseService();

        final items = await fetchService.fetchAll();
        if (items.isEmpty) return true;

        final ids = items.map((e) => e.id).toList();
        final newIds = await dbService.getNewIds(ids);

        final newItems =
            items.where((e) => newIds.contains(e.id)).toList();
        if (newItems.isNotEmpty) {
          await dbService.insertNewsBatch(newItems);
        }
      } catch (e) {
        print('[WorkManager] 后台任务失败: $e');
      }
    } else if (taskName == 'bg_test') {
      // 后台测试任务：插入一条测试通知
      try {
        final dbService = DatabaseService();
        final now = DateTime.now().toIso8601String();
        final item = NewsItem(
          id: 'bg_test_${DateTime.now().millisecondsSinceEpoch}',
          title: '后台测试通知 — ${now.substring(11, 19)}',
          link: '',
          date: now.substring(0, 10),
          source: 'debug',
          createdAt: now,
        );
        await dbService.insertNewsBatch([item]);
        print('[WorkManager] 后台测试通知已插入');
      } catch (e) {
        print('[WorkManager] 后台测试失败: $e');
      }
    }
    return true;
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. 初始化通知服务
  final notifService = NotificationService();
  await notifService.initialize();

  // 2. 设置通知点击回调
  NotificationService.onNotificationTap = (link) async {
    final uri = Uri.parse(link);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  };

  // 3. 初始化 WorkManager 后台定时检查
  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);

  // 4. 读取用户设置的检查间隔
  final prefs = await SharedPreferences.getInstance();
  final intervalMinutes =
      prefs.getInt('check_interval_minutes') ?? _defaultIntervalMinutes;

  // 5. 注册定期任务
  await Workmanager().registerPeriodicTask(
    _taskName,
    _taskName,
    frequency: Duration(minutes: intervalMinutes),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '华工通知',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const HomeScreen(),
        '/settings': (context) => const SettingsScreen(),
      },
    );
  }
}
