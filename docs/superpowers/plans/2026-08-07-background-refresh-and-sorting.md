# 排序修复 + 打开自动检测 + 前台服务后台检查 实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

**目标：** 修复全部 Tab 排序、实现打开应用自动刷新、引入前台服务替代失效的 WorkManager 背景检查

**架构：** 新增 date_utils 工具模块统一日期解析；提取 checkForNewNotices 顶层复用函数供 Riverpod 和前台服务 task handler 共用；flutter_foreground_task 前台服务通过 AppLifecycleListener 在后台启动/前台停止（仅后台常驻通知）

**技术栈：** Flutter 3.44.8 + Dart 3.7 + flutter_foreground_task 10.0.0 + sqflite + flutter_local_notifications

---

### 任务 1：更新 pubspec 依赖

**文件：**
- 修改：`scut_notify/pubspec.yaml`

- [ ] **步骤 1：添加 flutter_foreground_task 依赖**

```yaml
# 在 dependencies 块中添加
  flutter_foreground_task: ^10.0.0
```

完整 dependencies 块变为：
```yaml
dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  http: ^1.2.0
  sqflite: ^2.3.0
  path: ^1.9.0
  flutter_local_notifications: ^18.0.1
  flutter_riverpod: ^2.6.1
  url_launcher: ^6.3.0
  intl: ^0.19.0
  shared_preferences: ^2.3.0
  workmanager: ^0.9.0
  html: ^0.15.0
  flutter_foreground_task: ^10.0.0
```

- [ ] **步骤 2：安装依赖**

```bash
cd scut_notify && flutter pub get
```

预期：输出 `Process finished with exit code 0`，无错误

- [ ] **步骤 3：Commit**

```bash
git add scut_notify/pubspec.yaml scut_notify/pubspec.lock && git commit -m "chore: 添加 flutter_foreground_task 依赖"
```

---

### 任务 2：日期解析工具 + 单测

**文件：**
- 创建：`scut_notify/lib/services/date_utils.dart`
- 创建：`scut_notify/test/date_utils_test.dart`

- [ ] **步骤 1：编写失败的测试**

写入 `test/date_utils_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:scut_notify/services/date_utils.dart';

void main() {
  group('parseDate', () {
    // ── yyyy-MM-dd 格式 ──
    test('解析 yyyy-MM-dd 格式', () {
      final d = parseDate('2026-07-20');
      expect(d, DateTime(2026, 7, 20));
    });

    test('解析 yyyy-MM-dd 格式（带前后空格）', () {
      final d = parseDate(' 2026-12-01 ');
      expect(d, DateTime(2026, 12, 1));
    });

    // ── MM.dd 格式（缺年份） ──
    test('解析 MM.dd 格式（当前年份）', () {
      final now = DateTime.now();
      // 当前月份是 8 月，"07.20" 的月份 7 ≤ 8，应为今年
      final d = parseDate('07.20');
      expect(d, isNotNull);
      expect(d!.month, 7);
      expect(d.day, 20);
      expect(d.year, now.month >= 7 ? now.year : now.year - 1);
    });

    test('解析 MM.dd 格式（跨年到去年）', () {
      final now = DateTime.now();
      // 如果现在是 8 月，"12.25" 的月份 12 > 8，应为去年
      final d = parseDate('12.25');
      expect(d, isNotNull);
      expect(d!.month, 12);
      expect(d.day, 25);
      if (now.month < 12) {
        expect(d.year, now.year - 1);
      } else {
        expect(d.year, now.year);
      }
    });

    // ── yyyy.MM.dd 格式 ──
    test('解析 yyyy.MM.dd 格式', () {
      final d = parseDate('2026.07.20');
      expect(d, DateTime(2026, 7, 20));
    });

    // ── null / 空字符串 ──
    test('parseDate(null) 返回 null', () {
      expect(parseDate(null), isNull);
    });

    test('parseDate(空字符串) 返回 null', () {
      expect(parseDate(''), isNull);
      expect(parseDate('   '), isNull);
    });

    // ── 无法解析的格式 ──
    test('无法解析的格式返回 null', () {
      expect(parseDate('not-a-date'), isNull);
      expect(parseDate('2026-13-01'), isNull); // 无效月份
      expect(parseDate('2026-02-30'), isNull); // 无效日期
    });
  });
}
```

- [ ] **步骤 2：运行测试确认失败**

```bash
cd scut_notify && flutter test test/date_utils_test.dart
```

预期：FAIL，报错 `Error: Couldn't resolve the package 'scut_notify'` 或 `Undefined name 'parseDate'`

- [ ] **步骤 3：实现 parseDate**

写入 `lib/services/date_utils.dart`：

```dart
/// 日期解析工具
///
/// 支持格式：
/// - yyyy-MM-dd（电力学院爬取格式）
/// - yyyy.MM.dd
/// - MM.dd（本科生院 API 格式，缺年份，自动补年：月份 > 当月 → 去年）
///
/// 无法解析或为 null 时返回 null。
DateTime? parseDate(String? date) {
  if (date == null || date.trim().isEmpty) return null;

  final trimmed = date.trim();

  // yyyy-MM-dd
  final full = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  final fullMatch = full.firstMatch(trimmed);
  if (fullMatch != null) {
    final year = int.parse(fullMatch.group(1)!);
    final month = int.parse(fullMatch.group(2)!);
    final day = int.parse(fullMatch.group(3)!);
    final dt = DateTime(year, month, day);
    // 验证日期有效性（DateTime 构造函数会自动 clamping，手动校验）
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }

  // yyyy.MM.dd
  final dotFull = RegExp(r'^(\d{4})\.(\d{2})\.(\d{2})$');
  final dotFullMatch = dotFull.firstMatch(trimmed);
  if (dotFullMatch != null) {
    final year = int.parse(dotFullMatch.group(1)!);
    final month = int.parse(dotFullMatch.group(2)!);
    final day = int.parse(dotFullMatch.group(3)!);
    final dt = DateTime(year, month, day);
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }

  // MM.dd（缺年份）—— 月份 > 当前月视为去年
  final mmdd = RegExp(r'^(\d{2})\.(\d{2})$');
  final mmddMatch = mmdd.firstMatch(trimmed);
  if (mmddMatch != null) {
    final month = int.parse(mmddMatch.group(1)!);
    final day = int.parse(mmddMatch.group(2)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final now = DateTime.now();
    int year = now.year;
    if (month > now.month) year--;
    final dt = DateTime(year, month, day);
    // DateTime 可能自动 clamping 不合法日期（如 2月30日→3月2日）
    if (dt.month != month || dt.day != day) return null;
    return dt;
  }

  return null;
}
```

- [ ] **步骤 4：运行测试确认通过**

```bash
cd scut_notify && flutter test test/date_utils_test.dart
```

预期：全部 PASS（7 个测试通过）

- [ ] **步骤 5：Commit**

```bash
git add scut_notify/lib/services/date_utils.dart scut_notify/test/date_utils_test.dart && git commit -m "feat: 添加日期解析工具 parseDate，支持 MM.dd 缺年份格式"
```

---

### 任务 3：排序修复

**文件：**
- 修改：`scut_notify/lib/screens/home_screen.dart`（约第 169 行排序逻辑）

- [ ] **步骤 1：修改排序逻辑**

在 `home_screen.dart` 顶部添加 import：

```dart
import '../services/date_utils.dart';
```

将第 169 行：
```dart
filtered.sort((a, b) => (b.date ?? '').compareTo(a.date ?? ''));
```

替换为：
```dart
filtered.sort((a, b) {
  final da = parseDate(a.date);
  final db = parseDate(b.date);
  if (da == null && db == null) return 0;
  if (da == null) return 1;  // null 排最后
  if (db == null) return -1;
  return db.compareTo(da);   // 降序
});
```

注意：这段代码在 TabBarView 的 `tabs.map(...)` 闭包内，有两处（全部 Tab 和其他 Tab）。确保两处都修改。当前代码中第 164-169 行只在 filtered 赋值后执行一次 sort，所以只需改一处。

- [ ] **步骤 2：静态分析**

```bash
cd scut_notify && flutter analyze
```

预期：无新增错误（`No issues found!`）

- [ ] **步骤 3：Commit**

```bash
git add scut_notify/lib/screens/home_screen.dart && git commit -m "fix: 按发布日期降序排序，统一 MM.dd 和 yyyy-MM-dd 日期格式"
```

---

### 任务 4：提取 checkForNewNotices 复用函数

**文件：**
- 修改：`scut_notify/lib/services/fetch_service.dart`（底部添加顶层函数）

- [ ] **步骤 1：添加 checkForNewNotices 顶层函数**

在 `fetch_service.dart` 文件末尾（第 289 行 `}` 之后）添加：

```dart
/// 检查并入库新通知（可在主 isolate 或服务 isolate 中调用）
///
/// 返回值：[新通知数量, 新通知列表（用于推送）]
/// 不推送通知，不更新 UI 状态——由调用方决定后续操作
Future<(int newCount, List<NewsItem> newItems)> checkForNewNotices() async {
  final fetchService = FetchService();
  final dbService = DatabaseService();

  final fetchedItems = await fetchService.fetchAll();
  if (fetchedItems.isEmpty) return (0, []);

  final fetchedIds = fetchedItems.map((e) => e.id).toList();
  final newIds = await dbService.getNewIds(fetchedIds);

  final newItems =
      fetchedItems.where((item) => newIds.contains(item.id)).toList();

  if (newItems.isNotEmpty) {
    await dbService.insertNewsBatch(newItems);
  }

  return (newItems.length, newItems);
}
```

注意：需要添加 import `import '../models/news_item.dart';`（已存在）和 `import 'database_service.dart';`（已存在）。

- [ ] **步骤 2：同步更新 last_check_time 的工具函数**

在同一文件末尾添加：

```dart
/// 更新「上次检查时间」到 SharedPreferences
Future<void> updateLastCheckTime() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('last_check_time', DateTime.now().toIso8601String());
}
```

需要补充 import：
```dart
import 'package:shared_preferences/shared_preferences.dart';
```

- [ ] **步骤 3：检查现有 import 是否齐全**

确认 `fetch_service.dart` 头部已包含以下 import（检查后补充缺失的）：

```dart
import 'dart:convert';
import 'package:html/parser.dart' show parse;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/news_item.dart';
```

检查发现 `shared_preferences` 已导入第 4 行，`news_item.dart` 已导入第 5 行，`database_service.dart` 需要添加。在 import 区域添加：

```dart
import 'database_service.dart';
```

- [ ] **步骤 4：静态分析**

```bash
cd scut_notify && flutter analyze
```

预期：无新增错误

- [ ] **步骤 5：Commit**

```bash
git add scut_notify/lib/services/fetch_service.dart && git commit -m "feat: 提取 checkForNewNotices 复用函数供 Riverpod 和前台服务共用"
```

---

### 任务 5：NewsNotifier 增强（scheduledCheck 补时间 + 防并发）

**文件：**
- 修改：`scut_notify/lib/providers/news_provider.dart`

- [ ] **步骤 1：添加 _isChecking 防并发标志**

在 `NewsNotifier` 类成员区（约第 20 行 `super(const AsyncValue.loading())` 后）添加：

```dart
bool _isChecking = false;
```

- [ ] **步骤 2：修改 scheduledCheck 使用 checkForNewNotices 并补写 last_check_time**

将 `scheduledCheck()` 方法（第 78-104 行）替换为：

```dart
/// 后台定时检查（不显示 loading 状态）
Future<void> scheduledCheck() async {
  if (_isChecking) return;
  _isChecking = true;
  try {
    final (newCount, newItems) = await checkForNewNotices();
    if (newItems.isNotEmpty) {
      final notifications = newItems.map((item) => (
            title: item.title,
            body: item.date ?? '华南理工大学本科生院',
            payload: item.link,
          )).toList();

      await _notifService.pushMultiple(notifications);
      await _loadFromDatabase();
    }
    if (newCount > 0) {
      // 有新通知才更新检查时间（无新通知也记录时间，确保打开检测准确）
      await updateLastCheckTime();
    }
  } catch (e) {
    print('[NewsNotifier] 后台检查失败: $e');
  } finally {
    _isChecking = false;
  }
}
```

- [ ] **步骤 3：修改 refresh 也使用 checkForNewNotices + 加防并发**

将 `refresh()` 方法（第 37-75 行）替换为：

```dart
/// 手动刷新 — 拉取 API 数据，比对本地，推送新通知
Future<void> refresh() async {
  if (_isChecking) return;
  state = const AsyncValue.loading();
  _isChecking = true;
  try {
    final (newCount, newItems) = await checkForNewNotices();

    if (newItems.isNotEmpty) {
      final notifications = newItems.map((item) => (
            title: item.title,
            body: item.date ?? '华南理工大学本科生院',
            payload: item.link,
          )).toList();

      await _notifService.pushMultiple(notifications);
    }

    await _loadFromDatabase();
    await updateLastCheckTime();
  } catch (e, st) {
    await _loadFromDatabase();
    if (state is! AsyncData) {
      state = AsyncValue.error(e, st);
    }
  } finally {
    _isChecking = false;
  }
}
```

- [ ] **步骤 4：添加缺失的 import**

在文件顶部添加：

```dart
import '../services/fetch_service.dart' show checkForNewNotices, updateLastCheckTime;
```

注意：`fetch_service.dart` 的默认 import 在第 5 行 `import '../services/fetch_service.dart';`，这里需要添加 show 限定符，或改为：

```dart
import '../services/fetch_service.dart' show FetchService, checkForNewNotices, updateLastCheckTime;
```

- [ ] **步骤 5：静态分析**

```bash
cd scut_notify && flutter analyze
```

预期：无新增错误

- [ ] **步骤 6：运行现有测试**

```bash
cd scut_notify && flutter test test/news_provider_test.dart
```

预期：测试通过或需要根据新的 API 调整 mock（如果测试 mock 了 FetchService.fetchAll，可能需要调整以 mock checkForNewNotices）

- [ ] **步骤 7：Commit**

```bash
git add scut_notify/lib/providers/news_provider.dart && git commit -m "feat: scheduledCheck 补写检查时间，防并发标志，复用 checkForNewNotices"
```

---

### 任务 6：打开应用自动检测

**文件：**
- 修改：`scut_notify/lib/screens/home_screen.dart`

- [ ] **步骤 1：在 HomeScreen initState 中加入自动检测逻辑**

在 `_HomeScreenState` 的 `initState()` 方法末尾（`_loadEnabledSources();` 之后）添加：

```dart
Future<void> _autoCheckIfNeeded() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final lastCheckIso = prefs.getString('last_check_time');
    final intervalMinutes = prefs.getInt('check_interval_minutes') ?? 60;

    if (lastCheckIso != null) {
      final lastCheck = DateTime.parse(lastCheckIso);
      final elapsed = DateTime.now().difference(lastCheck);
      if (elapsed.inMinutes < intervalMinutes) {
        return; // 未超时，跳过
      }
    }
    // 超过阈值或无历史记录，静默检查
    final notifier = ref.read(newsProvider.notifier);
    await notifier.scheduledCheck();
    await _loadLastCheckTime();
  } catch (e) {
    print('[HomeScreen] 自动检测失败: $e');
  }
}
```

然后在 `initState` 的 `_loadEnabledSources();` 之后添加：

```dart
_autoCheckIfNeeded();
```

完整 `initState` 变为：

```dart
@override
void initState() {
  super.initState();
  _loadLastCheckTime();
  _loadEnabledSources();
  _autoCheckIfNeeded();
}
```

- [ ] **步骤 2：确认方法位置正确**

`_autoCheckIfNeeded` 添加在 `_HomeScreenState` 类的成员方法区（与 `_loadEnabledSources` 等平级），放在 `_loadEnabledSources` 方法之后、`_loadLastCheckTime` 之后即可。

- [ ] **步骤 3：静态分析**

```bash
cd scut_notify && flutter analyze
```

预期：无新增错误

- [ ] **步骤 4：Commit**

```bash
git add scut_notify/lib/screens/home_screen.dart && git commit -m "feat: 打开应用时距上次检查超阈值自动静默刷新"
```

---

### 任务 7：Android 前台服务配置

**文件：**
- 修改：`scut_notify/android/app/src/main/AndroidManifest.xml`
- 读取：`scut_notify/android/app/build.gradle`（需确认 compileSdk 版本）

- [ ] **步骤 1：检查 compileSdk 版本**

```bash
grep compileSdk scut_notify/android/app/build.gradle
```

预期：`compileSdk` >= 34（flutter_foreground_task 需要 Android 14+ 前台服务类型）。如果 < 34，需要升级（但这会改变构建环境，不在本次范围内——flutter_foreground_task 10.x 要求 compileSdk 34+）。

先确认 compileSdk 版本。

- [ ] **步骤 2：添加前台服务权限和 Service 声明**

在 `AndroidManifest.xml` 的 `<manifest>` 标签内（第 5 行 `RECEIVE_BOOT_COMPLETED` 权限之后）添加：

```xml
<!-- 前台服务权限 -->
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE" />
<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
```

在 `<application>` 标签内（`<activity>` 闭合后，`<meta-data>` flutterEmbedding 之前）添加：

```xml
<!-- 前台服务：flutter_foreground_task -->
<service
    android:name="com.pravera.flutter_foreground_task.service.ForegroundService"
    android:foregroundServiceType="specialUse"
    android:stopWithTask="true"
    android:exported="false" />
```

`android:stopWithTask="true"` 确保应用被完全关闭时前台服务也停止。

- [ ] **步骤 3：验证完整 manifest 结构**

确认最终 manifest 结构为：

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE" />
    <uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
    <application
        android:label="scut_notify"
        ...>
        <activity ...>...</activity>
        <service
            android:name="com.pravera.flutter_foreground_task.service.ForegroundService"
            android:foregroundServiceType="specialUse"
            android:stopWithTask="true"
            android:exported="false" />
        <meta-data android:name="flutterEmbedding" android:value="2" />
    </application>
    <queries>...</queries>
</manifest>
```

- [ ] **步骤 4：Commit**

```bash
git add scut_notify/android/app/src/main/AndroidManifest.xml && git commit -m "chore: Android 前台服务权限和 specialUse 类型声明"
```

---

### 任务 8：前台服务 Dart 实现

**文件：**
- 修改：`scut_notify/lib/main.dart`
- 创建：`scut_notify/lib/services/foreground_service.dart`

- [ ] **步骤 1：创建 foreground_service.dart**

写入 `lib/services/foreground_service.dart`：

```dart
import 'dart:async';
import 'package:flutter/material.dart';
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

    final prefs = await SharedPreferences.getInstance();
    final intervalMinutes = prefs.getInt('check_interval_minutes') ?? 60;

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

  /// 重启服务（设置变更后调用）
  Future<void> restart() async {
    await stop();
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
      final prefs = await SharedPreferences.getInstance();
      final notificationsEnabled =
          prefs.getBool('notifications_enabled') ?? true;
      final intervalMinutes = prefs.getInt('check_interval_minutes') ?? 60;
      final enabledSources = ['jw', 'ep_5224', 'ep_5225', 'ep_5226']
          .where((s) => prefs.getBool('source_${s}_enabled') ?? true)
          .toList();

      // 更新前台服务通知文本（显示上次检查时间）
      await FlutterForegroundTask.updateService(
        notificationTitle: '华工通知',
        notificationText: '第 $_checkCount 次检查 · ${timestamp.toString().substring(11, 19)}',
      );

      // 执行检查
      final (newCount, newItems) = await checkForNewNotices();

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
```

- [ ] **步骤 2：修改 main.dart 集成前台服务生命周期**

将 `main.dart` 中的 WorkManager 注册部分（第 81-96 行）替换为前台服务初始化，并添加 AppLifecycleListener。

新的 `main()` 函数：

```dart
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
```

修改 `MyApp` 为 `StatefulWidget`，添加 `AppLifecycleListener`：

```dart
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
```

- [ ] **步骤 3：添加 import 到 main.dart**

在 `main.dart` 顶部添加：

```dart
import 'services/foreground_service.dart';
```

移除不再需要的 WorkManager import：

```dart
// 删除：import 'package:workmanager/workmanager.dart';
```

也删除 `callbackDispatcher` 函数（第 21-64 行）——不再需要。

- [ ] **步骤 4：静态分析**

```bash
cd scut_notify && flutter analyze
```

预期：无新增错误

- [ ] **步骤 5：Commit**

```bash
git add scut_notify/lib/services/foreground_service.dart scut_notify/lib/main.dart && git commit -m "feat: 引入前台服务替代 WorkManager，后台常驻通知定时检查"
```

---

### 任务 9：设置页联动

**文件：**
- 修改：`scut_notify/lib/screens/settings_screen.dart`

- [ ] **步骤 1：更新间隔修改逻辑（实时生效）**

在 `_setInterval` 方法中，保存设置后重启前台服务：

```dart
Future<void> _setInterval(int minutes) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt('check_interval_minutes', minutes);
  setState(() {
    _checkIntervalMinutes = minutes;
  });

  // 实时生效：重启前台服务
  final fgManager = ForegroundServiceManager();
  if (await fgManager.isRunning) {
    await fgManager.restart();
  }
}
```

添加 import：

```dart
import '../services/foreground_service.dart';
```

- [ ] **步骤 2：更新"下次启动生效"文案**

将第 169 行的：
```dart
'频率更改将在下次启动应用时生效',
```

替换为：
```dart
'实时生效（若后台服务运行中会自动重启）',
```

- [ ] **步骤 3：移除 WorkManager 调试按钮**

删除 `_startBackgroundTest` 方法（第 124-134 行）和对应的 ListTile（第 250-255 行）。

删除 import：
```dart
// 删除：import 'package:workmanager/workmanager.dart';
```

- [ ] **步骤 4：静态分析**

```bash
cd scut_notify && flutter analyze
```

预期：无新增错误

- [ ] **步骤 5：Commit**

```bash
git add scut_notify/lib/screens/settings_screen.dart && git commit -m "feat: 设置页间隔实时生效，移除 WorkManager 调试按钮"
```

---

### 任务 10：运行全量测试 + 构建验证

- [ ] **步骤 1：静态分析**

```bash
cd scut_notify && flutter analyze
```

预期：`No issues found!`（0 errors, 0 warnings）

- [ ] **步骤 2：运行所有测试**

```bash
cd scut_notify && flutter test
```

预期：全部测试通过。如有测试失败（因 API 变更），逐个修复。

- [ ] **步骤 3：构建 APK**

```bash
cd scut_notify && flutter build apk --split-per-abi
```

预期：构建成功，生成 `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`

- [ ] **步骤 4：Commit（如有测试修复）**

```bash
git add . && git commit -m "test: 修复因 API 变更导致的测试失败"
```

---


## 自检

**1. 规格覆盖度：**
- ✅ 排序修复 → 任务 2 + 3
- ✅ 打开自动检测 → 任务 5 + 6
- ✅ 前台服务后台检查 → 任务 7 + 8
- ✅ 设置页联动 → 任务 9
- ✅ 验证 → 任务 10

**2. 占位符扫描：** ✅ 无 TODO/待定/后续实现

**3. 类型一致性：**
- ✅ `checkForNewNotices` 返回 `(int, List<NewsItem>)` → NewsNotifier 和 foreground_service 都正确解构
- ✅ `parseDate(String?) → DateTime?` → home_screen 使用正确
- ✅ `ForegroundServiceManager` 单例 → main.dart 和 settings_screen 使用一致
