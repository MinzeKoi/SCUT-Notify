import 'package:flutter/material.dart';
import '../models/news_item.dart';

/// 新闻列表项组件
/// 展示标题、日期、来源，未读项标题加粗+红色圆点标记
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
                      fontWeight:
                          isUnread ? FontWeight.bold : FontWeight.normal,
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
      case 'ep_5224':
        return '电力教职工';
      case 'ep_5225':
        return '电力本科生';
      case 'ep_5226':
        return '电力研究生';
      default:
        return source;
    }
  }
}
