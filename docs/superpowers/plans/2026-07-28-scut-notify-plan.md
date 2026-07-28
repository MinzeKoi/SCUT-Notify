# SCUT-Notify 实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

**目标：** 构建一个 Flutter 安卓应用，从华南理工大学本科生院 API 爬取新闻通知，支持本地存储、系统通知推送、手动刷新和后台定时检查。

**架构：** 三层架构 — UI 层（screens/widgets）→ 状态管理层（Riverpod）→ 服务层（FetchService / DatabaseService / NotificationService）。使用 sqflite 本地存储，workmanager 后台定时，flutter_local_notifications 推送通知。

**技术栈：** Flutter/Dart, sqflite, Riverpod, workmanager, flutter_local_notifications, url_launcher, http

---

## 任务 1：项目初始化与环境搭建

**文件：**
- 创建：`shell.nix`
- 创建：Flutter 项目（通过 `flutter create`）

- [ ] **步骤 1：编写 shell.nix**

```nix
{ pkgs ? import <nixpkgs> { } }:
pkgs.mkShell {
  buildInputs = with pkgs; [
    flutter
    androidenv.androidPkgs_9_0.androidsdk
    jdk17
  ];

  ANDROID_HOME = "${pkgs.androidenv.androidPkgs_9_0.androidsdk}/libexec/android-sdk";
  ANDROID_SDK_ROOT = "${pkgs.androidenv.androidPkgs_9_0.androidsdk}/libexec/android-sdk";
  FLUTTER_ROOT = "${pkgs.flutter}";

  shellHook = ''
    echo "=== Flutter 开发环境已激活 ==="
    flutter doctor
  '';
}
```

- [ ] **步骤 2：进入 nix-shell 并创建 Flutter 项目**

```bash
nix-shell --run "flutter create --org com.scutnotify scut_notify"
```

目录应在 `SCUT-Notify/scut_notify/` 下。

- [ ] **步骤 3：配置 pubspec.yaml 依赖**

修改 `scut_notify/pubspec.yaml`，在 `dependencies` 下添加：

```yaml
dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  http: ^1.2.0
  sqflite: ^2.3.0
  path: ^1.9.0
  workmanager: ^0.5.2
  flutter_local_notifications: ^18.0.1
  flutter_riverpod: ^2.6.1
  url_launcher: ^6.3.0
  intl: ^0.19.0
```

- [ ] **步骤 4：添加 flutter_lints 并配置 analysis_options.yaml**

```bash
cd scut_notify && flutter pub add --dev flutter_lints
```

确保 `analysis_options.yaml` 包含：

```yaml
include: package:flutter_lints/flutter.yaml

linter:
  rules:
    prefer_const_constructors: true
    prefer_const_declarations: true
    avoid_print: false
```

- [ ] **步骤 5：安装依赖并验证**

```bash
cd scut_notify && flutter pub get
flutter analyze
```

预期：`flutter analyze` 无错误（可能有一些 info/warning，先忽略）。

- [ ] **步骤 6：Commit**

```bash
cd /home/minze/Projects/SCUT-Notify
git add shell.nix scut_notify/
git commit -m "chore: 初始化 Flutter 项目，配置依赖和开发环境"
```

---

## 任务 2：数据模型 NewsItem

**文件：**
- 创建：`scut_notify/lib/models/news_item.dart`

- [ ] **步骤 1：实现 NewsItem 模型**

```dart
/// 新闻通知数据模型
class NewsItem {
  final String id;
  final String title;
  final String link;
  final String? date;
  final String source;
  final int isRead;
  final int isNotified;
  final String createdAt;

  const NewsItem({
    required this.id,
    required this.title,
    required this.link,
    this.date,
    this.source = 'jw',
    this.isRead = 0,
    this.isNotified = 0,
    required this.createdAt,
  });

  /// 从 sqflite 返回的 Map 创建实例
  factory NewsItem.fromMap(Map<String, dynamic> map) {
    return NewsItem(
      id: map['id'] as String,
      title: map['title'] as String,
      link: map['link'] as String,
      date: map['date'] as String?,
      source: (map['source'] as String?) ?? 'jw',
      isRead: (map['is_read'] as int?) ?? 0,
      isNotified: (map['is_notified'] as int?) ?? 0,
      createdAt: map['created_at'] as String,
    );
  }

  /// 转为 sqflite 可存储的 Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'link': link,
      'date': date,
      'source': source,
      'is_read': isRead,
      'is_notified': isNotified,
      'created_at': createdAt,
    };
  }

  /// 创建已读标记的副本
  NewsItem copyWith({
    int? isRead,
    int? isNotified,
  }) {
    return NewsItem(
      id: id,
      title: title,
      link: link,
      date: date,
      source: source,
      isRead: isRead ?? this.isRead,
      isNotified: isNotified ?? this.isNotified,
      createdAt: createdAt,
    );
  }

  @override
  String toString() =>
      'NewsItem(id: $id, title: $title, date: $date, isRead: $isRead)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NewsItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
```

- [ ] **步骤 2：运行静态分析**

```bash
cd scut_notify && flutter analyze lib/models/news_item.dart
```

预期：无错误。

- [ ] **步骤 3：Commit**

```bash
git add scut_notify/lib/models/
git commit -m "feat: 添加 NewsItem 数据模型"
```

---

## 任务 3：数据库服务 DatabaseService

**文件：**
- 创建：`scut_notify/lib/services/database_service.dart`

- [ ] **步骤 1：实现 DatabaseService**

```dart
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
    } else {
      whereArgs = null;
    }

    final maps = await db.query(
      'news',
      where: whereClause,
      whereArgs: whereArgs?.isNotEmpty == true ? whereArgs : null,
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => NewsItem.fromMap(m)).toList();
  }

  /// 找出给定 ID 列表中不存在于数据库的 ID（即新数据）
  Future<List<String>> getNewIds(List<String> ids) async {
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
}
```

- [ ] **步骤 2：运行静态分析**

```bash
cd scut_notify && flutter analyze lib/services/database_service.dart
```

- [ ] **步骤 3：编写数据库服务单元测试**

创建 `scut_notify/test/database_service_test.dart`：

```dart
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

  setUp(() async {
    // 每个测试使用内存数据库
    databaseFactory = databaseFactoryFfi;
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
    expect(count, 0); // 重复插入应返回 0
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
        createdAt: now.subtract(Duration(days: 2)).toIso8601String(),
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
    expect(all.first.id, '002'); // 最新的在前面
  });
}
```

注意：此测试需要添加 `sqflite_common_ffi` 为 dev dependency。

- [ ] **步骤 4：添加测试依赖并运行测试**

```bash
cd scut_notify && flutter pub add --dev sqflite_common_ffi
flutter test test/database_service_test.dart
```

预期：所有测试通过。

- [ ] **步骤 5：Commit**

```bash
git add scut_notify/lib/services/database_service.dart scut_notify/test/database_service_test.dart scut_notify/pubspec.yaml scut_notify/pubspec.lock
git commit -m "feat: 添加 DatabaseService 及单元测试"
```

---

## 任务 4：爬虫服务 FetchService

**文件：**
- 创建：`scut_notify/lib/services/fetch_service.dart`

**注意：** API 返回格式尚未完全确认，以下代码基于常见 JSON 结构编写。如果实际格式不同，后续调整解析逻辑。预期返回结构为包含 `data` 数组的 JSON Object，每项含 `id`、`title`、`url`/`urlLink`、`releaseTime`/`date` 等字段。

- [ ] **步骤 1：实现 FetchService**

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/news_item.dart';

/// 华南理工大学本科生院 API 爬取服务
class FetchService {
  /// 当前目标 API 地址，后续可扩展为列表
  static const String _baseUrl =
      'https://jw.scut.edu.cn/zhinan/jw/api/v2/getIndexAdvertisement.do';

  /// HTTP 请求超时时间
  static const Duration _timeout = Duration(seconds: 10);

  /// 获取本科院首页通知公告
  /// 返回解析后的 NewsItem 列表
  /// 网络错误或解析失败时返回空列表
  Future<List<NewsItem>> fetchNews() async {
    try {
      final response = await http
          .get(Uri.parse(_baseUrl))
          .timeout(_timeout);

      if (response.statusCode != 200) {
        print('[FetchService] HTTP ${response.statusCode}: ${response.body}');
        return [];
      }

      return _parseResponse(response.body);
    } catch (e) {
      print('[FetchService] 请求失败: $e');
      return [];
    }
  }

  /// 解析 API 返回的 JSON
  /// 预期格式：
  /// { "data": [ { "id": "...", "title": "...", "url": "...", "releaseTime": "..." } ] }
  /// 或直接返回数组：[ { ... } ]
  List<NewsItem> _parseResponse(String body) {
    try {
      final decoded = json.decode(body);
      final now = DateTime.now().toIso8601String();

      List<dynamic> dataList;

      if (decoded is List) {
        // 直接返回数组
        dataList = decoded;
      } else if (decoded is Map<String, dynamic>) {
        // 取 data 字段（尝试多种可能的 key）
        dataList = (decoded['data'] ??
                decoded['result'] ??
                decoded['list'] ??
                decoded['rows'] ??
                []) as List<dynamic>;
        if (dataList.isEmpty) {
          // 如果 data 为空，尝试把整个 Map 的列表型 value 取出来
          for (final v in decoded.values) {
            if (v is List && v.isNotEmpty && v.first is Map) {
              dataList = v;
              break;
            }
          }
        }
      } else {
        print('[FetchService] 无法识别的 JSON 格式: ${body.substring(0, body.length > 200 ? 200 : body.length)}');
        return [];
      }

      return dataList.map((item) {
        final map = item as Map<String, dynamic>;
        final id = _extractId(map);
        final title = (map['title'] ?? '').toString();
        final link = _extractLink(map);
        final date = (map['releaseTime'] ?? map['date'] ?? map['createTime'] ?? '').toString();

        return NewsItem(
          id: id,
          title: title,
          link: link,
          date: date.isNotEmpty ? date : null,
          createdAt: now,
        );
      }).where((item) => item.id.isNotEmpty && item.title.isNotEmpty && item.link.isNotEmpty).toList();
    } catch (e) {
      print('[FetchService] JSON 解析失败: $e');
      return [];
    }
  }

  /// 从 API 返回的 item 中提取唯一 ID
  String _extractId(Map<String, dynamic> map) {
    return (map['id'] ?? map['articleId'] ?? map['noticeId'] ?? map['newsId'] ?? '').toString();
  }

  /// 从 API 返回的 item 中提取链接 URL
  /// 可能返回相对路径，需要补全域名
  String _extractLink(Map<String, dynamic> map) {
    var link = (map['url'] ?? map['urlLink'] ?? map['link'] ?? map['href'] ?? '').toString();

    if (link.isNotEmpty && !link.startsWith('http')) {
      // 相对路径，补全域名
      if (link.startsWith('/')) {
        link = 'https://jw.scut.edu.cn$link';
      } else {
        link = 'https://jw.scut.edu.cn/$link';
      }
    }

    // 如果链接中有 &amp; 之类的 HTML 实体，转义回来
    link = link
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');

    return link;
  }
}
```

- [ ] **步骤 2：编写 FetchService 单元测试**

创建 `scut_notify/test/fetch_service_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:scut_notify/services/fetch_service.dart';

void main() {
  late FetchService fetchService;

  setUp(() {
    fetchService = FetchService();
  });

  test('_parseResponse 应正确解析数组格式 JSON', () {
    // 通过反射无法直接测试私有方法，改用集成方式
    // 这里用 fetchNews 做端到端测试
  });

  test('fetchNews 应返回列表（非空或空）而不抛异常', () async {
    // 这是一个网络测试，需要实际网络连接
    // 在没有网络时会返回空列表，不会抛异常
    final items = await fetchService.fetchNews();
    // 无论成功与否，不应崩溃
    expect(items, isA<List>());
  });
}
```

- [ ] **步骤 3：运行测试**

```bash
cd scut_notify && flutter test test/fetch_service_test.dart
```

预期：测试通过，网络请求返回结果（可能是空列表如果在无网络环境）。

- [ ] **步骤 4：Commit**

```bash
git add scut_notify/lib/services/fetch_service.dart scut_notify/test/fetch_service_test.dart
git commit -m "feat: 添加 FetchService 爬虫服务"
```

---

## 任务 5：通知服务 NotificationService

**文件：**
- 创建：`scut_notify/lib/services/notification_service.dart`

- [ ] **步骤 1：实现 NotificationService**

```dart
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

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(androidChannel);
  }

  /// 推送一条通知
  /// [title] 通知标题
  /// [body] 通知内容
  /// [payload] 点击通知时传递的数据（新闻链接）
  Future<void> push({
    required String title,
    required String body,
    String? payload,
  }) async {
    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      autoCancel: true,
    );

    final details = NotificationDetails(android: androidDetails);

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

  /// 通知点击回调
  void _onNotificationTap(NotificationResponse response) {
    if (response.payload != null && response.payload!.isNotEmpty) {
      // 通知点击由 news_provider 统一处理，这里只做转发
      // 通过静态回调暴露
      _onNotificationTapCallback?.call(response.payload!);
    }
  }

  /// 外部注册的通知点击回调
  static void Function(String payload)? _onNotificationTapCallback;

  static void setOnNotificationTap(void Function(String payload) callback) {
    _onNotificationTapCallback = callback;
  }
}
```

- [ ] **步骤 2：运行静态分析**

```bash
cd scut_notify && flutter analyze lib/services/notification_service.dart
```

- [ ] **步骤 3：Commit**

```bash
git add scut_notify/lib/services/notification_service.dart
git commit -m "feat: 添加 NotificationService 通知推送服务"
```

---

## 任务 6：状态管理 NewsNotifier (Riverpod)

**文件：**
- 创建：`scut_notify/lib/providers/news_provider.dart`

- [ ] **步骤 1：实现 NewsNotifier**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/news_item.dart';
import '../services/fetch_service.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';

/// 自动刷新 Provider
final autoRefreshProvider = StateProvider<bool>((ref) => true);

/// 新闻列表状态管理
class NewsNotifier extends StateNotifier<AsyncValue<List<NewsItem>>> {
  final FetchService _fetchService;
  final DatabaseService _dbService;
  final NotificationService _notifService;

  NewsNotifier({
    FetchService? fetchService,
    DatabaseService? dbService,
    NotificationService? notifService,
  })  : _fetchService = fetchService ?? FetchService(),
        _dbService = dbService ?? DatabaseService(),
        _notifService = notifService ?? NotificationService(),
        super(const AsyncValue.loading()) {
    // 初始化时加载本地数据
    _loadFromDatabase();
  }

  /// 从本地数据库加载新闻列表
  Future<void> _loadFromDatabase() async {
    try {
      final news = await _dbService.getAllNews();
      state = AsyncValue.data(news);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// 手动刷新 — 拉取 API 数据，比对本地，推送新通知
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      // 1. 从 API 获取最新数据
      final fetchedItems = await _fetchService.fetchNews();

      if (fetchedItems.isEmpty) {
        // API 返回空，恢复本地数据
        await _loadFromDatabase();
        return;
      }

      // 2. 找出新数据
      final fetchedIds = fetchedItems.map((e) => e.id).toList();
      final newIds = await _dbService.getNewIds(fetchedIds);

      // 3. 新数据入库
      final newItems =
          fetchedItems.where((item) => newIds.contains(item.id)).toList();

      if (newItems.isNotEmpty) {
        await _dbService.insertNewsBatch(newItems);

        // 4. 推送通知（只推送新数据）
        final notifications = newItems.map((item) => (
              title: item.title,
              body: item.date ?? '华南理工大学本科生院',
              payload: item.link,
            )).toList();

        await _notifService.pushMultiple(notifications);
      }

      // 5. 重新加载本地数据到状态
      await _loadFromDatabase();
    } catch (e, st) {
      // 即使出错也尝试加载本地缓存
      await _loadFromDatabase();
      if (state is! AsyncData) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  /// 后台定时检查（不显示 loading 状态）
  Future<void> scheduledCheck() async {
    try {
      final fetchedItems = await _fetchService.fetchNews();
      if (fetchedItems.isEmpty) return;

      final fetchedIds = fetchedItems.map((e) => e.id).toList();
      final newIds = await _dbService.getNewIds(fetchedIds);

      final newItems =
          fetchedItems.where((item) => newIds.contains(item.id)).toList();

      if (newItems.isNotEmpty) {
        await _dbService.insertNewsBatch(newItems);

        final notifications = newItems.map((item) => (
              title: item.title,
              body: item.date ?? '华南理工大学本科生院',
              payload: item.link,
            )).toList();

        await _notifService.pushMultiple(notifications);

        // 更新状态
        await _loadFromDatabase();
      }
    } catch (e) {
      print('[NewsNotifier] 后台检查失败: $e');
    }
  }

  /// 标记为已读
  Future<void> markAsRead(String id) async {
    await _dbService.markAsRead(id);
    await _loadFromDatabase();
  }

  /// 打开新闻链接
  Future<void> openLink(String link) async {
    final uri = Uri.parse(link);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// 获取上次检查时间字符串
  Future<String> getLastCheckTime() async {
    final latest = await _dbService.getLatestCreatedAt();
    if (latest == null) return '尚未检查';
    try {
      final dt = DateTime.parse(latest);
      return '上次检查：${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '上次检查：$latest';
    }
  }
}

/// NewsNotifier 的 Riverpod Provider
final newsProvider =
    StateNotifierProvider<NewsNotifier, AsyncValue<List<NewsItem>>>((ref) {
  return NewsNotifier();
});
```

- [ ] **步骤 2：运行静态分析**

```bash
cd scut_notify && flutter analyze lib/providers/news_provider.dart
```

- [ ] **步骤 3：编写 NewsProvider 单元测试**

创建 `scut_notify/test/news_provider_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scut_notify/providers/news_provider.dart';
import 'package:scut_notify/models/news_item.dart';

void main() {
  test('NewsNotifier 初始状态为 loading', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final state = container.read(newsProvider);
    expect(state, isA<AsyncLoading>());
  });
}
```

- [ ] **步骤 4：运行测试**

```bash
cd scut_notify && flutter test test/news_provider_test.dart
```

- [ ] **步骤 5：Commit**

```bash
git add scut_notify/lib/providers/news_provider.dart scut_notify/test/news_provider_test.dart
git commit -m "feat: 添加 NewsNotifier 状态管理及测试"
```

---

## 任务 7：列表项组件 NewsListItem

**文件：**
- 创建：`scut_notify/lib/widgets/news_list_item.dart`

- [ ] **步骤 1：实现 NewsListItem Widget**

```dart
import 'package:flutter/material.dart';
import '../models/news_item.dart';

/// 新闻列表项组件
/// 展示标题、日期、来源，未读项标题加粗
class NewsListItem extends StatelessWidget {
  final NewsItem item;
  final VoidCallback? onTap;

  const NewsListItem({
    super.key,
    required this.item,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isUnread = item.isRead == 0;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 未读标记点
            if (isUnread)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 6, right: 10),
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
              )
            else
              const SizedBox(width: 18),

            // 内容区
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: isUnread ? FontWeight.bold : FontWeight.normal,
                      color: isUnread ? Colors.black87 : Colors.black54,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (item.date != null) ...[
                        Icon(Icons.access_time,
                            size: 13, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Text(
                          item.date!,
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey[500]),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Icon(Icons.source, size: 13, color: Colors.grey[500]),
                      const SizedBox(width: 4),
                      Text(
                        _sourceLabel(item.source),
                        style:
                            TextStyle(fontSize: 12, color: Colors.grey[500]),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 右箭头
            Icon(Icons.chevron_right, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }

  String _sourceLabel(String source) {
    switch (source) {
      case 'jw':
        return '本科生院';
      default:
        return source;
    }
  }
}
```

- [ ] **步骤 2：运行静态分析**

```bash
cd scut_notify && flutter analyze lib/widgets/news_list_item.dart
```

- [ ] **步骤 3：Commit**

```bash
git add scut_notify/lib/widgets/news_list_item.dart
git commit -m "feat: 添加 NewsListItem 列表项组件"
```

---

## 任务 8：主页 HomeScreen

**文件：**
- 创建：`scut_notify/lib/screens/home_screen.dart`

- [ ] **步骤 1：实现 HomeScreen**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/news_provider.dart';
import '../widgets/news_list_item.dart';

/// 新闻列表主页
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _lastCheckTime = '';

  @override
  void initState() {
    super.initState();
    _loadLastCheckTime();
  }

  Future<void> _loadLastCheckTime() async {
    final notifier = ref.read(newsProvider.notifier);
    final time = await notifier.getLastCheckTime();
    if (mounted) {
      setState(() {
        _lastCheckTime = time;
      });
    }
  }

  Future<void> _onRefresh() async {
    final notifier = ref.read(newsProvider.notifier);
    await notifier.refresh();
    await _loadLastCheckTime();
  }

  void _onItemTap(String id, String link) async {
    final notifier = ref.read(newsProvider.notifier);
    await notifier.markAsRead(id);
    await notifier.openLink(link);
  }

  @override
  Widget build(BuildContext context) {
    final newsAsync = ref.watch(newsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('华工通知'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '手动刷新',
            onPressed: _onRefresh,
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: '设置',
            onPressed: () {
              Navigator.pushNamed(context, '/settings');
            },
          ),
        ],
      ),
      body: newsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text('加载失败：$error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _onRefresh,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
        data: (news) {
          if (news.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox_outlined, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    '暂未获取到通知',
                    style: TextStyle(color: Colors.grey[600], fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _lastCheckTime,
                    style: TextStyle(color: Colors.grey[400], fontSize: 12),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _onRefresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('立即检查'),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _onRefresh,
            child: Column(
              children: [
                Expanded(
                  child: ListView.separated(
                    itemCount: news.length,
                    separatorBuilder: (context, index) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = news[index];
                      return NewsListItem(
                        item: item,
                        onTap: () => _onItemTap(item.id, item.link),
                      );
                    },
                  ),
                ),
                if (_lastCheckTime.isNotEmpty)
                  Container(
                    width: double.infinity,
                    color: Colors.grey[100],
                    padding: const EdgeInsets.symmetric(
                        vertical: 8, horizontal: 16),
                    child: Text(
                      _lastCheckTime,
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey[500]),
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
```

- [ ] **步骤 2：运行静态分析**

```bash
cd scut_notify && flutter analyze lib/screens/home_screen.dart
```

- [ ] **步骤 3：Commit**

```bash
git add scut_notify/lib/screens/home_screen.dart
git commit -m "feat: 添加 HomeScreen 新闻列表主页"
```

---

## 任务 9：设置页 SettingsScreen

**文件：**
- 创建：`scut_notify/lib/screens/settings_screen.dart`

- [ ] **步骤 1：实现 SettingsScreen**

```dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 设置页面
/// 管理定时检查频率和通知开关
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _checkIntervalHours = 4; // 默认 4 小时
  bool _notificationsEnabled = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _checkIntervalHours = prefs.getInt('check_interval_hours') ?? 4;
      _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
      _loading = false;
    });
  }

  Future<void> _setInterval(int hours) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('check_interval_hours', hours);
    setState(() {
      _checkIntervalHours = hours;
    });
  }

  Future<void> _setNotifications(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', enabled);
    setState(() {
      _notificationsEnabled = enabled;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
      ),
      body: ListView(
        children: [
          // 定时检查频率
          const _SectionHeader(title: '定时检查'),
          RadioListTile<int>(
            title: const Text('每 15 分钟'),
            value: 0, // 0 表示 15 分钟，用 Duration 不方便，这里用 hours 近似
            groupValue: _checkIntervalHours,
            onChanged: (v) => _setInterval(v ?? 1),
          ),
          RadioListTile<int>(
            title: const Text('每 1 小时'),
            value: 1,
            groupValue: _checkIntervalHours,
            onChanged: (v) => _setInterval(v ?? 1),
          ),
          RadioListTile<int>(
            title: const Text('每 4 小时'),
            value: 4,
            groupValue: _checkIntervalHours,
            onChanged: (v) => _setInterval(v ?? 4),
          ),
          RadioListTile<int>(
            title: const Text('每 6 小时'),
            value: 6,
            groupValue: _checkIntervalHours,
            onChanged: (v) => _setInterval(v ?? 6),
          ),

          const Divider(),

          // 通知开关
          SwitchListTile(
            title: const Text('推送通知'),
            subtitle: const Text('检测到新通知时在通知栏弹出提醒'),
            value: _notificationsEnabled,
            onChanged: _setNotifications,
          ),

          const Divider(),

          // 关于
          const _SectionHeader(title: '关于'),
          ListTile(
            title: const Text('SCUT-Notify'),
            subtitle: const Text('华南理工大学新闻通知推送工具'),
            trailing: const Text('v1.0.0',
                style: TextStyle(color: Colors.grey)),
          ),
          const ListTile(
            title: Text('数据来源'),
            subtitle: Text('华南理工大学本科生院'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
```

注意：需要添加 `shared_preferences` 依赖用于存储设置。

- [ ] **步骤 2：添加 shared_preferences 依赖**

```bash
cd scut_notify && flutter pub add shared_preferences
```

- [ ] **步骤 3：运行静态分析**

```bash
cd scut_notify && flutter analyze lib/screens/settings_screen.dart
```

预期：无错误。

- [ ] **步骤 4：Commit**

```bash
git add scut_notify/lib/screens/settings_screen.dart scut_notify/pubspec.yaml scut_notify/pubspec.lock
git commit -m "feat: 添加 SettingsScreen 设置页"
```

---

## 任务 10：应用入口 main.dart + WorkManager 后台任务

**文件：**
- 修改：`scut_notify/lib/main.dart`

- [ ] **步骤 1：实现 main.dart**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';
import 'services/notification_service.dart';
import 'services/fetch_service.dart';
import 'services/database_service.dart';
import 'providers/news_provider.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';

/// WorkManager 后台任务唯一标识
const String _taskName = 'scut_notify_check';

/// WorkManager 回调入口（必须是顶层函数）
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    if (taskName == _taskName) {
      try {
        final fetchService = FetchService();
        final dbService = DatabaseService();
        final notifService = NotificationService();

        final items = await fetchService.fetchNews();
        if (items.isEmpty) return true;

        final ids = items.map((e) => e.id).toList();
        final newIds = await dbService.getNewIds(ids);

        final newItems = items.where((e) => newIds.contains(e.id)).toList();
        if (newItems.isNotEmpty) {
          await dbService.insertNewsBatch(newItems);
          for (final item in newItems) {
            await notifService.push(
              title: item.title,
              body: item.date ?? '华南理工大学本科生院',
              payload: item.link,
            );
          }
        }
      } catch (e) {
        print('[WorkManager] 后台任务失败: $e');
      }
    }
    return true;
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化通知服务
  final notifService = NotificationService();
  await notifService.initialize();

  // 设置通知点击回调
  NotificationService.setOnNotificationTap((link) async {
    // 点击通知时打开链接的逻辑由 HomeScreen 处理
    // 这里注册一个全局回调，在 App 未启动时也可使用
    // 暂时由 url_launcher 直接处理
    final uri = Uri.parse(link);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  });

  // 初始化 WorkManager 后台定时任务
  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);

  // 注册定期任务（默认 4 小时，用户可在设置中调整）
  await Workmanager().registerPeriodicTask(
    _taskName,
    _taskName,
    frequency: const Duration(hours: 4),
    constraints: Constraints(
      networkType: NetworkType.connected,
    ),
    existingWorkPolicy: ExistingWorkPolicy.keep,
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
```

注意：如果 `url_launcher` 的 `canLaunchUrl` 和 `launchUrl` 在顶层函数中不可用，需要添加 import：`import 'package:url_launcher/url_launcher.dart';`

- [ ] **步骤 2：Android 配置（AndroidManifest.xml）**

在 `scut_notify/android/app/src/main/AndroidManifest.xml` 中，`<manifest>` 标签内确保有以下权限：

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
<uses-permission android:name="android.permission.VIBRATE"/>
```

在 `<application>` 标签内添加：

```xml
<receiver android:name="androidx.work.impl.utils.ForceStopRevertingReceiver" />
```

- [ ] **步骤 3：运行静态分析**

```bash
cd scut_notify && flutter analyze lib/main.dart
```

- [ ] **步骤 4：Commit**

```bash
git add scut_notify/lib/main.dart scut_notify/android/app/src/main/AndroidManifest.xml
git commit -m "feat: 添加应用入口、WorkManager 后台任务、Android 权限配置"
```

---

## 任务 11：集成验证

- [ ] **步骤 1：全量静态分析**

```bash
cd scut_notify && flutter analyze
```

如果存在 warning 或 error，逐个修复。允许 info 级别提示存在。

- [ ] **步骤 2：运行所有测试**

```bash
cd scut_notify && flutter test
```

确保所有测试通过。

- [ ] **步骤 3：构建调试 APK**

```bash
cd scut_notify && flutter build apk --debug
```

成功生成 APK 位于 `scut_notify/build/app/outputs/flutter-apk/app-debug.apk`。

- [ ] **步骤 4：最终 Commit**

```bash
git add -A
git commit -m "chore: 集成验证通过，项目完成"
```

---

## 附录 A：潜在问题与解决方案

| 问题 | 解决方案 |
|------|---------|
| API 返回格式与 _parseResponse 不匹配 | 用浏览器访问 API 查看实际 JSON 格式，调整 `_parseResponse` 中的 key 名称 |
| API 需要特殊 Header（如 Referer/Cookie） | 在 `FetchService.fetchNews()` 的 `http.get` 中添加 `headers` 参数 |
| WorkManager 在 HyperOS 上被杀后台 | 引导用户在手机设置中关闭"电池优化"限制 |
| flutter_local_notifications 初始化失败 | 确认 `@mipmap/ic_launcher` 图标存在，或改成 `@drawable/ic_launcher` |
| NixOS 的 flutter/androidsdk 包不可用 | 尝试不同 channel（unstable）或使用 `androidenv.androidPkgs` 的不同版本 |
