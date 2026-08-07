import 'dart:async';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fetch_service.dart' show checkForNewNotices, updateLastCheckTime;
import 'notification_service.dart';

/// 前台服务管理
class ForegroundServiceManager {
  static final ForegroundServiceManager _instance =
      ForegroundServiceManager._internal();
  factory ForegroundServiceManager() => _instance;
  ForegroundServiceManager._internal();

  bool _initialized = false;

  /// 在 main() 中调用，初始化通信端口
  void initCommunication() {
    if (_initialized) return;
    FlutterForegroundTask.initCommunicationPort();
    _initialized = true;
  }

  /// 初始化前台服务配置（在 Widget build 之后调用）
  Future<void> init({required int intervalMinutes}) async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'scut_notify_fg_service',
        channelName: '华工通知后台服务',
        channelDescription: '应用在后台运行时保持通知检查',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction
            .repeat(intervalMinutes * 60 * 1000), // 分钟转毫秒
        autoRunOnBoot: false, // 不需要开机自启（与后台才启动策略一致）
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  /// 请求必要权限
  Future<void> requestPermissions() async {
    // 通知权限
    final notifPerm =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notifPerm != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    // 电池优化豁免
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
  }

  /// 启动前台服务
  Future<void> start() async {
    if (await FlutterForegroundTask.isRunningService) return;

    await FlutterForegroundTask.startService(
      serviceId: 256,
      notificationTitle: '华工通知',
      notificationText: '后台运行中，定时检查新通知',
      notificationIcon: null,
      callback: startCallback,
      serviceTypes: [ForegroundServiceTypes.specialUse],
    );
  }

  /// 停止前台服务
  Future<void> stop() async {
    if (!await FlutterForegroundTask.isRunningService) return;
    await FlutterForegroundTask.stopService();
  }

  /// 重启服务（设置变更后调用），重新读取间隔并应用
  Future<void> restart() async {
    await stop();
    final prefs = await SharedPreferences.getInstance();
    final intervalMinutes = prefs.getInt('check_interval_minutes') ?? 60;
    await init(intervalMinutes: intervalMinutes);
    await start();
  }

  /// 检查服务是否运行中
  Future<bool> get isRunning => FlutterForegroundTask.isRunningService;
}

// ── 顶层回调函数及 TaskHandler ──

/// 前台服务启动回调（必须是顶层函数）
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(NotifyTaskHandler());
}

/// 前台服务任务处理器
class NotifyTaskHandler extends TaskHandler {
  int _checkCount = 0;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    print('[FG Task] onStart, starter: ${starter.name}');
  }

  @override
  void onRepeatEvent(DateTime timestamp) async {
    _checkCount++;
    print('[FG Task] 第 $_checkCount 次检查');
    try {
      // 重新读取设置（用户可能在运行时改了）
      // 服务 isolate 的 SharedPreferences 有独立缓存，需 reload 获取主 isolate 最新设置
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final notificationsEnabled =
          prefs.getBool('notifications_enabled') ?? true;

      // 更新前台服务通知文本（显示上次检查时间）
      await FlutterForegroundTask.updateService(
        notificationTitle: '华工通知',
        notificationText: '第 $_checkCount 次检查 · ${timestamp.toString().substring(11, 19)}',
      );

      // 执行检查
      final (_, newItems) = await checkForNewNotices();

      if (newItems.isNotEmpty && notificationsEnabled) {
        // 在服务 isolate 中使用 NotificationService 推送
        final notifService = NotificationService();
        for (final item in newItems) {
          await notifService.push(
            title: item.title,
            body: item.date ?? '华南理工大学',
            payload: item.link,
          );
        }
      }

      // 更新检查时间
      await updateLastCheckTime();
    } catch (e) {
      print('[FG Task] 检查失败: $e');
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    print('[FG Task] onDestroy, isTimeout: $isTimeout, 共检查 $_checkCount 次');
  }
}
