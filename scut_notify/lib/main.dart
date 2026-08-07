import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'services/notification_service.dart';
import 'services/foreground_service.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';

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

  // 3. 初始化前台服务通信端口
  ForegroundServiceManager().initCommunication();

  // 4. 不再注册 WorkManager 定时任务（前台服务接管）

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initForegroundService();
  }

  Future<void> _initForegroundService() async {
    final prefs = await SharedPreferences.getInstance();
    final intervalMinutes = prefs.getInt('check_interval_minutes') ?? 60;

    final fgManager = ForegroundServiceManager();
    await fgManager.init(intervalMinutes: intervalMinutes);
    await fgManager.requestPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fgManager = ForegroundServiceManager();
    if (state == AppLifecycleState.paused) {
      fgManager.start();
    } else if (state == AppLifecycleState.resumed) {
      fgManager.stop();
    }
  }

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
