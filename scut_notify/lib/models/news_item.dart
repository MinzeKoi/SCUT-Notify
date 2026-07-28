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
