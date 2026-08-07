import 'dart:convert';
import 'package:html/parser.dart' show parse;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/news_item.dart';
import 'database_service.dart';

/// 华南理工大学本科生院 API 爬取服务
class FetchService {
  /// 当前目标 API 地址
  static const String _baseUrl =
      'https://jw.scut.edu.cn/zhinan/jw/api/v2/findInformNotice.do';

  /// 每次拉取的页大小
  static const int _pageSize = 20;

  /// HTTP 请求超时时间
  static const Duration _timeout = Duration(seconds: 10);

  /// 获取本科院通知公告列表
  /// [pageNo] 页码，从 1 开始
  /// 返回解析后的 NewsItem 列表
  /// 网络错误或解析失败时返回空列表
  Future<List<NewsItem>> fetchNews({int pageNo = 1}) async {
    try {
      final uri =
          Uri.parse('$_baseUrl?pageNo=$pageNo&pageSize=$_pageSize&tag=0');
      final response =
          await http.post(uri).timeout(_timeout);

      if (response.statusCode != 200) {
        print(
            '[FetchService] HTTP ${response.statusCode}: ${response.body}');
        return [];
      }

      return _parseResponse(response.body);
    } catch (e) {
      print('[FetchService] 请求失败: $e');
      return [];
    }
  }

  /// 解析 API 返回的 JSON
  /// 本科院实际格式：
  /// { "data": { "list": [ { "id": "...", "title": "...", "createDate": "MM.dd" } ] } }
  List<NewsItem> _parseResponse(String body) {
    try {
      final decoded = json.decode(body);
      final now = DateTime.now().toIso8601String();

      List<dynamic> dataList;

      if (decoded is List) {
        dataList = decoded;
      } else if (decoded is Map<String, dynamic>) {
        // 新 API：data.list，旧 API：data 直接是数组
        final data = decoded['data'];
        if (data is List) {
          dataList = data;
        } else if (data is Map<String, dynamic>) {
          dataList = (data['list'] ??
                  data['rows'] ??
                  []) as List<dynamic>;
        } else {
          dataList = [];
        }
      } else {
        print('[FetchService] 无法识别的 JSON 格式');
        return [];
      }

      return dataList.map((item) {
        final map = item as Map<String, dynamic>;
        final id = _extractId(map);
        // 标题：新 API 用 title，旧 API 用 name
        final title = (map['title'] ?? map['name'] ?? '').toString();
        final link = _extractLink(map, id);
        // 日期：新 API 用 createDate（格式 "MM.dd"）
        final date = (map['createDate'] ??
                map['releaseTime'] ??
                map['date'] ??
                '')
            .toString();

        return NewsItem(
          id: id,
          title: title,
          link: link,
          date: date.isNotEmpty ? date : null,
          createdAt: now,
        );
      }).where((item) =>
          item.id.isNotEmpty &&
          item.title.isNotEmpty &&
          item.link.isNotEmpty).toList();
    } catch (e) {
      print('[FetchService] JSON 解析失败: $e');
      return [];
    }
  }

  /// 从 API 返回的 item 中提取唯一 ID
  String _extractId(Map<String, dynamic> map) {
    final id = (map['id'] ??
            map['articleId'] ??
            map['noticeId'] ??
            map['newsId'] ??
            '')
        .toString();
    if (id.isNotEmpty) return id;
    // 所有 id 字段都不存在时，用 title 的 hash 兜底
    final title = (map['title'] ?? map['name'] ?? '').toString();
    return title.isNotEmpty ? title.hashCode.toString() : '';
  }

  /// 从 API 返回的 item 中提取链接 URL
  /// 优先使用 link/url 字段；没有时基于 id 构造 SPA 详情链接
  String _extractLink(Map<String, dynamic> map, String id) {
    var link = (map['url'] ??
            map['urlLink'] ??
            map['link'] ??
            map['href'] ??
            '')
        .toString();

    if (link.isNotEmpty) {
      if (!link.startsWith('http')) {
        if (link.startsWith('/')) {
          link = 'https://jw.scut.edu.cn$link';
        } else {
          link = 'https://jw.scut.edu.cn/$link';
        }
      }
      link = link
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>');
    } else if (id.isNotEmpty) {
      // 新 API 无 link 字段，用 SPA 路由拼接
      link =
          'https://jw.scut.edu.cn/dist/#/detail/index?id=$id&type=notice';
    }

    return link;
  }

  // ── 电力学院 HTML 爬取 ──

  /// 电力学院各栏目配置
  static const List<({String source, String url})> _epColumns = [
    (source: 'ep_5224', url: 'https://www2.scut.edu.cn/ep/5224/list.htm'),
    (source: 'ep_5225', url: 'https://www2.scut.edu.cn/ep/5225/list.htm'),
    (source: 'ep_5226', url: 'https://www2.scut.edu.cn/ep/5226/list.htm'),
  ];

  /// 每个栏目爬取的页数
  static const int _epPages = 2;

  /// 获取所有来源的通知（本科生院 + 电力学院开启的栏目）
  Future<List<NewsItem>> fetchAll() async {
    final prefs = await SharedPreferences.getInstance();
    final allItems = <NewsItem>[];

    // 本科生院
    if (_isSourceEnabled(prefs, 'jw')) {
      final jwItems = await fetchNews();
      allItems.addAll(jwItems);
    }

    // 电力学院（只拉取开启的栏目）
    for (final col in _epColumns) {
      if (_isSourceEnabled(prefs, col.source)) {
        try {
          final items = await _fetchEpColumn(col);
          allItems.addAll(items);
        } catch (e) {
          print('[FetchService] 电力学院 $col.source 失败: $e');
        }
      }
    }

    // 模拟通知源（调试用）
    final mockItems = await _fetchMock();
    allItems.addAll(mockItems);

    return allItems;
  }

  /// 检查某个来源是否启用（默认启用）
  bool _isSourceEnabled(SharedPreferences prefs, String source) {
    return prefs.getBool('source_${source}_enabled') ?? true;
  }

  /// 爬取电力学院单个栏目
  Future<List<NewsItem>> _fetchEpColumn(
    ({String source, String url}) col,
  ) async {
    final allItems = <NewsItem>[];
    for (int page = 1; page <= _epPages; page++) {
      final url = '${col.url}${page > 1 ? '?page=$page' : ''}';
      final html = await _fetchEpPage(url);
      final items = _parseEpPage(html, col.source);
      allItems.addAll(items);
    }
    return allItems;
  }

  /// 获取单个 HTML 页面
  Future<String> _fetchEpPage(String url) async {
    final response = await http.get(Uri.parse(url)).timeout(_timeout);
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    // 服务器未声明 charset，手动用 UTF-8 解码
    return utf8.decode(response.bodyBytes);
  }

  /// 解析电力学院列表页 HTML
  /// 提取标题（从 <a title="...">）、链接和日期
  List<NewsItem> _parseEpPage(String html, String source) {
    final items = <NewsItem>[];
    final now = DateTime.now().toIso8601String();

    // 正则匹配：href + title + 链接文本
    // 格式：<a href="/ep/2026/0720/c5224a632753/page.htm" target="_blank" title="标题">标题</a>
    final linkRegex = RegExp(
      r'''<a[^>]*href=["'](/ep/\d+/\d+/c(\d+)a(\d+)/page\.htm)["'][^>]*title=["']([^"']*)["'][^>]*>([^<]*)</a>''',
    );

    for (final match in linkRegex.allMatches(html)) {
      final href = match.group(1)!;
      final columnId = match.group(2)!;
      final articleId = match.group(3)!;
      final title = match.group(4)!.trim();
      final id = 'c${columnId}a$articleId';
      final link = 'https://www2.scut.edu.cn$href';

      if (title.isEmpty && id.isEmpty) continue;

      // 尝试在链接附近提取日期（格式 yyyy-MM-dd）
      final date = _extractDateNear(html, match.start);

      items.add(NewsItem(
        id: id,
        title: title,
        link: link,
        date: date,
        source: source,
        createdAt: now,
      ));
    }

    return items;
  }

  /// 在给定位置附近查找日期字符串
  String? _extractDateNear(String html, int pos) {
    // 在匹配位置前后 300 字符内查找 yyyy-MM-dd 格式
    final start = (pos - 200).clamp(0, html.length);
    final end = (pos + 300).clamp(0, html.length);
    final context = html.substring(start, end);
    final dateMatch = RegExp(r'(\d{4}-\d{2}-\d{2})').firstMatch(context);
    return dateMatch?.group(1);
  }

  /// 读取模拟通知源（调试用）
  /// 从 SharedPreferences 读取 JSON，复用 _parseResponse 解析
  Future<List<NewsItem>> _fetchMock() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final json = prefs.getString('mock_news_json');
      if (json == null || json.trim().isEmpty) return [];

      final items = _parseResponse(json);
      return items.map((item) => NewsItem(
        id: item.id,
        title: item.title,
        link: item.link,
        date: item.date,
        source: 'mock',
        isRead: 0,
        isNotified: 0,
        createdAt: item.createdAt,
      )).toList();
    } catch (e) {
      print('[FetchService] 模拟通知源解析失败: $e');
      return [];
    }
  }
}

/// 检查并入库新通知（可在主 isolate 或服务 isolate 中调用）
///
/// 返回值：[新通知数量, 新通知列表（用于推送）]
/// 不推送通知，不更新 UI 状态——由调用方决定后续操作
Future<(int newCount, List<NewsItem> newItems)> checkForNewNotices() async {
  final fetchService = FetchService();
  final dbService = DatabaseService();

  final fetchedItems = await fetchService.fetchAll();
  if (fetchedItems.isEmpty) return (0, <NewsItem>[]);

  final fetchedIds = fetchedItems.map((e) => e.id).toList();
  final newIds = await dbService.getNewIds(fetchedIds);

  final newItems =
      fetchedItems.where((item) => newIds.contains(item.id)).toList();

  if (newItems.isNotEmpty) {
    await dbService.insertNewsBatch(newItems);
  }

  return (newItems.length, newItems);
}

/// 更新「上次检查时间」到 SharedPreferences
Future<void> updateLastCheckTime() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('last_check_time', DateTime.now().toIso8601String());
}
