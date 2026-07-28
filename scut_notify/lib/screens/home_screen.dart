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
                  Icon(Icons.inbox_outlined,
                      size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    '暂未获取到通知',
                    style:
                        TextStyle(color: Colors.grey[600], fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _lastCheckTime,
                    style:
                        TextStyle(color: Colors.grey[400], fontSize: 12),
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
                    separatorBuilder: (context, index) =>
                        const Divider(height: 1),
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
