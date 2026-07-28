import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/news_item.dart';

/// 华南理工大学本科生院 API 爬取服务
class FetchService {
  /// 当前目标 API 地址
  static const String _baseUrl =
      'https://jw.scut.edu.cn/zhinan/jw/api/v2/getIndexAdvertisement.do';

  /// HTTP 请求超时时间
  static const Duration _timeout = Duration(seconds: 10);

  /// 获取本科院首页通知公告
  /// 返回解析后的 NewsItem 列表
  /// 网络错误或解析失败时返回空列表
  Future<List<NewsItem>> fetchNews() async {
    try {
      final response =
          await http.get(Uri.parse(_baseUrl)).timeout(_timeout);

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
  /// { "data": [ { "name": "标题", "link": "https://..", "bannerUrl": "https://.." } ] }
  List<NewsItem> _parseResponse(String body) {
    try {
      final decoded = json.decode(body);
      final now = DateTime.now().toIso8601String();

      List<dynamic> dataList;

      if (decoded is List) {
        dataList = decoded;
      } else if (decoded is Map<String, dynamic>) {
        dataList = (decoded['data'] ??
                decoded['result'] ??
                decoded['list'] ??
                decoded['rows'] ??
                []) as List<dynamic>;
        if (dataList.isEmpty) {
          for (final v in decoded.values) {
            if (v is List && v.isNotEmpty && v.first is Map) {
              dataList = v;
              break;
            }
          }
        }
      } else {
        print('[FetchService] 无法识别的 JSON 格式');
        return [];
      }

      return dataList.map((item) {
        final map = item as Map<String, dynamic>;
        // 标题：本科院 API 用 name，其他来源可能用 title
        final title = (map['name'] ?? map['title'] ?? '').toString();
        final link = _extractLink(map);
        // 唯一标识：优先用 URL 的 hash（本科院 API 没有独立 id 字段）
        final id = _extractId(map, link);
        // 日期：本科院 API 没有日期字段
        final date = (map['releaseTime'] ??
                map['date'] ??
                map['createTime'] ??
                map['publishDate'] ??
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
  /// 优先用 id/articleId/noticeId/newsId 字段
  /// 都没有时用 link 的 hashCode 作为标识
  String _extractId(Map<String, dynamic> map, String link) {
    final explicitId = (map['id'] ??
            map['articleId'] ??
            map['noticeId'] ??
            map['newsId'] ??
            '')
        .toString();
    if (explicitId.isNotEmpty) return explicitId;
    // 本科院 API 没有独立 id，用 link 的 hash 作为唯一标识
    return link.isNotEmpty ? link.hashCode.toString() : '';
  }

  /// 从 API 返回的 item 中提取链接 URL
  /// 支持相对路径自动补全域名
  String _extractLink(Map<String, dynamic> map) {
    var link = (map['url'] ??
            map['urlLink'] ??
            map['link'] ??
            map['href'] ??
            '')
        .toString();

    if (link.isNotEmpty && !link.startsWith('http')) {
      if (link.startsWith('/')) {
        link = 'https://jw.scut.edu.cn$link';
      } else {
        link = 'https://jw.scut.edu.cn/$link';
      }
    }

    // HTML 实体转义
    link = link
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');

    return link;
  }
}
