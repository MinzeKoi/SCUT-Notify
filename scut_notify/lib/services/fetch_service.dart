import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/news_item.dart';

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
}
