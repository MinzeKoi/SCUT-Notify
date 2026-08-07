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

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  bool _fgReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initForegroundService();
  }

  Future<void> _initForegroundService() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final intervalMinutes = prefs.getInt('check_interval_minutes') ?? 60;

      final fgManager = ForegroundServiceManager();
      await fgManager.init(intervalMinutes: intervalMinutes);
      await fgManager.requestPermissions();
    } catch (e) {
      print('[MyApp] 前台服务初始化失败: $e');
      return;
    }
    if (mounted) _fgReady = true;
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
      _startServiceWhenReady(fgManager);
    } else if (state == AppLifecycleState.resumed) {
      fgManager.stop().catchError((_) {});
    }
  }

  /// 等待前台服务初始化完成后启动（最多等 5 秒）
  Future<void> _startServiceWhenReady(ForegroundServiceManager fgManager) async {
    for (int i = 0; i < 50 && !_fgReady; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (!_fgReady) return;
    // 等待期间若已切回前台，放弃启动（防止前台误启动服务）
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) {
      return;
    }
    try {
      await fgManager.start();
      // 启动期间若用户已切回前台，立即停止
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) {
        await fgManager.stop();
      }
    } catch (e) {
      print('[MyApp] 前台服务启动失败: $e');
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
