import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../constants.dart';
import '../providers/news_provider.dart';
import '../services/date_utils.dart';
import '../widgets/news_list_item.dart';

/// 新闻列表主页
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _lastCheckTime = '';
  List<String> _enabledSources = sourceKeys;
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadLastCheckTime();
    _loadEnabledSources();
    _autoCheckIfNeeded();
  }

  Future<void> _loadEnabledSources() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = sourceKeys
        .where((s) => prefs.getBool('source_${s}_enabled') ?? true)
        .toList();
    if (mounted) {
      setState(() => _enabledSources = enabled);
    }
  }

  Future<void> _loadLastCheckTime() async {
    final notifier = ref.read(newsProvider.notifier);
    final time = await notifier.getLastCheckTime();
    if (mounted) {
      setState(() => _lastCheckTime = time);
    }
  }

  Future<void> _autoCheckIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload(); // 获取服务 isolate 写入的最新检查时间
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

  Future<void> _onRefresh() async {
    await _loadEnabledSources();
    final notifier = ref.read(newsProvider.notifier);
    await notifier.refresh();
    await _loadLastCheckTime();
  }

  void _onItemTap(String id, String link) async {
    final notifier = ref.read(newsProvider.notifier);
    await notifier.markAsRead(id);
    await notifier.openLink(link);
  }

  /// 当前 Tab 对应的 source（全部=null）
  String? _currentSource() {
    if (_currentTabIndex == 0) return null;
    final idx = _currentTabIndex - 1;
    if (idx < _enabledSources.length) return _enabledSources[idx];
    return null;
  }

  Future<void> _markAllRead() async {
    final source = _currentSource();
    final notifier = ref.read(newsProvider.notifier);
    final count = await notifier.markAllAsRead(source: source);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已标记 $count 条为已读'),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final newsAsync = ref.watch(newsProvider);
    final tabs = ['全部', ..._enabledSources.map((s) => sourceLabels[s] ?? s)];

    return newsAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('华工通知')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('华工通知')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text('加载失败：$error'),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _onRefresh, child: const Text('重试')),
            ],
          ),
        ),
      ),
      data: (news) {
        // 计算当前 Tab 未读数
        final currentSource = _currentSource();
        final unreadCount = news
            .where((e) =>
                e.isRead == 0 &&
                (currentSource == null || e.source == currentSource))
            .length;

        return DefaultTabController(
          length: tabs.length,
          child: Builder(builder: (context) {
            final tabController = DefaultTabController.of(context);
            tabController.addListener(() {
              if (!tabController.indexIsChanging) {
                _currentTabIndex = tabController.index;
              }
            });

            return Scaffold(
              appBar: AppBar(
                title: const Text('华工通知'),
                actions: [
                  if (unreadCount > 0)
                    IconButton(
                      icon: const Icon(Icons.done_all),
                      tooltip: '全部已读',
                      onPressed: _markAllRead,
                    ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: '手动刷新',
                    onPressed: _onRefresh,
                  ),
                  IconButton(
                    icon: const Icon(Icons.settings),
                    tooltip: '设置',
                    onPressed: () async {
                      await Navigator.pushNamed(context, '/settings');
                      _loadEnabledSources();
                      _onRefresh();
                    },
                  ),
                ],
                bottom: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: tabs.map((t) => Tab(text: t)).toList(),
                ),
              ),
              body: Column(
                children: [
                  Expanded(
                    child: TabBarView(
                      children: tabs.map((tab) {
                        final source = tab == '全部'
                            ? null
                            : _enabledSources[tabs.indexOf(tab) - 1];
                        final filtered = source == null
                            ? news.where((e) => _enabledSources.contains(e.source)).toList()
                            : news.where((e) => e.source == source).toList();

                        // 按日期降序排列
                        filtered.sort((a, b) {
                          final da = parseDate(a.date);
                          final db = parseDate(b.date);
                          if (da == null && db == null) return 0;
                          if (da == null) return 1; // null 排最后
                          if (db == null) return -1;
                          return db.compareTo(da); // 降序
                        });

                        if (filtered.isEmpty) {
                          return RefreshIndicator(
                            onRefresh: _onRefresh,
                            child: ListView(
                              children: [
                                SizedBox(
                                  height:
                                      MediaQuery.of(context).size.height * 0.5,
                                  child: Center(
                                    child: Text(
                                      '暂无通知',
                                      style: TextStyle(
                                          color: Colors.grey[500],
                                          fontSize: 15),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        return RefreshIndicator(
                          onRefresh: _onRefresh,
                          child: ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (_, i) => NewsListItem(
                              item: filtered[i],
                              onTap: () => _onItemTap(
                                  filtered[i].id, filtered[i].link),
                            ),
                          ),
                        );
                      }).toList(),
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
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey[500]),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            );
          }),
        );
      },
    );
  }
}
