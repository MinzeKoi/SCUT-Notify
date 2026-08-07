import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/news_item.dart';
import '../services/fetch_service.dart'
    show checkForNewNotices, updateLastCheckTime;
import '../services/database_service.dart';
import '../services/notification_service.dart';

/// 新闻列表状态管理
class NewsNotifier extends StateNotifier<AsyncValue<List<NewsItem>>> {
  final DatabaseService _dbService;
  final NotificationService _notifService;
  bool _isChecking = false;

  NewsNotifier({
    DatabaseService? dbService,
    NotificationService? notifService,
  })  : _dbService = dbService ?? DatabaseService(),
        _notifService = notifService ?? NotificationService(),
        super(const AsyncValue.loading()) {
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

  /// 标记为已读
  Future<void> markAsRead(String id) async {
    await _dbService.markAsRead(id);
    await _loadFromDatabase();
  }

  /// 批量标记当前筛选来源的未读为已读
  /// [source] 为 null 时标记所有来源
  Future<int> markAllAsRead({String? source}) async {
    final currentList = state.valueOrNull ?? [];
    final toMark = currentList
        .where((item) =>
            item.isRead == 0 &&
            (source == null || item.source == source))
        .map((e) => e.id)
        .toList();
    if (toMark.isEmpty) return 0;
    final count = await _dbService.markMultipleAsRead(toMark);
    await _loadFromDatabase();
    return count;
  }

  /// 打开新闻链接（外部浏览器）
  Future<void> openLink(String link) async {
    final uri = Uri.parse(link);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// 获取上次检查时间字符串
  Future<String> getLastCheckTime() async {
    final prefs = await SharedPreferences.getInstance();
    final iso = prefs.getString('last_check_time');
    if (iso == null) return '尚未检查';
    try {
      final dt = DateTime.parse(iso);
      return '上次检查：${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '尚未检查';
    }
  }
}

/// NewsNotifier 的 Riverpod Provider
final newsProvider =
    StateNotifierProvider<NewsNotifier, AsyncValue<List<NewsItem>>>((ref) {
  return NewsNotifier();
});
