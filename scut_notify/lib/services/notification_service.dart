import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// 系统通知栏推送服务
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Android 通知通道 ID
  static const String _channelId = 'scut_notify_news';
  static const String _channelName = '华工通知';
  static const String _channelDescription = '华南理工大学新闻通知推送';

  /// 通知 ID 计数器
  int _notificationId = 0;

  /// 外部注册的通知点击回调
  static void Function(String payload)? onNotificationTap;

  /// 初始化通知通道和插件
  Future<void> initialize() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const initSettings = InitializationSettings(
      android: androidSettings,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // 创建 Android 通知通道
    const androidChannel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDescription,
      importance: Importance.high,
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.createNotificationChannel(androidChannel);

    // Android 13+ 必须请求通知权限
    await androidPlugin?.requestNotificationsPermission();
  }

  /// 推送一条通知
  Future<void> push({
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      autoCancel: true,
    );

    const details = NotificationDetails(android: androidDetails);

    final id = _notificationId++;
    await _plugin.show(id, title, body, details, payload: payload);
  }

  /// 推送多条通知
  Future<void> pushMultiple(
      List<({String title, String body, String payload})> notifications) async {
    for (final n in notifications) {
      await push(title: n.title, body: n.body, payload: n.payload);
    }
  }

  /// 通知点击回调（内部）
  void _onNotificationTap(NotificationResponse response) {
    if (response.payload != null && response.payload!.isNotEmpty) {
      onNotificationTap?.call(response.payload!);
    }
  }
}
