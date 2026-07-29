import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import '../../constants.dart';
import '../services/database_service.dart';
import '../services/notification_service.dart';

/// 设置页面
/// 管理定时检查频率和通知开关
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// 检查间隔（分钟），默认 60 分钟 = 1 小时
  int _checkIntervalMinutes = 60;
  bool _notificationsEnabled = true;
  bool _loading = true;

  /// 来源开关状态
  final Map<String, bool> _sourceEnabled = {};
  final _mockController = TextEditingController();

  /// 可选的检查间隔
  static const List<({String label, int minutes})> _intervalOptions = [
    (label: '每 15 分钟', minutes: 15),
    (label: '每 1 小时', minutes: 60),
    (label: '每 4 小时', minutes: 240),
    (label: '每 6 小时', minutes: 360),
  ];

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _checkIntervalMinutes = prefs.getInt('check_interval_minutes') ?? 60;
      _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
      _mockController.text = prefs.getString('mock_news_json') ?? '';
      for (final s in sourceKeys) {
        _sourceEnabled[s] = prefs.getBool('source_${s}_enabled') ?? true;
      }
      _loading = false;
    });
  }

  Future<void> _setInterval(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('check_interval_minutes', minutes);
    setState(() {
      _checkIntervalMinutes = minutes;
    });
  }

  Future<void> _setNotifications(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', enabled);
    setState(() {
      _notificationsEnabled = enabled;
    });
  }

  Future<void> _setSourceEnabled(String source, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('source_${source}_enabled', enabled);
    setState(() {
      _sourceEnabled[source] = enabled;
    });
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('确认清除'),
        content: const Text('将删除所有已存储的通知数据，不可撤销。继续？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await DatabaseService().clearAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已清除所有通知数据'), duration: Duration(seconds: 1)),
        );
      }
    }
  }

  Future<void> _saveMockAndRefresh() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mock_news_json', _mockController.text);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已保存，返回主页后将刷新'), duration: Duration(seconds: 1)),
      );
    }
  }

  void _sendTestNotification() {
    NotificationService().push(
      title: '测试通知',
      body: '这是一条测试通知 — ${DateTime.now().toString().substring(0, 19)}',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('测试通知已发送'), duration: Duration(seconds: 1)),
    );
  }

  void _startBackgroundTest() {
    Workmanager().registerOneOffTask(
      'bg_test',
      'bg_test',
      initialDelay: const Duration(minutes: 1),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('后台测试任务已注册，1分钟后执行'), duration: Duration(seconds: 2)),
    );
  }

  @override
  void dispose() {
    _mockController.dispose();
    super.dispose();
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
          const _SectionHeader(title: '定时检查'),
          RadioGroup<int>(
            groupValue: _checkIntervalMinutes,
            onChanged: (v) => _setInterval(v ?? _checkIntervalMinutes),
            child: Column(
              children: [
                ..._intervalOptions.map((option) => RadioListTile<int>(
                      title: Text(option.label),
                      value: option.minutes,
                    )),
                Padding(
                  padding: const EdgeInsets.only(left: 16, bottom: 8),
                  child: Text(
                    '频率更改将在下次启动应用时生效',
                    style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                  ),
                ),
              ],
            ),
          ),

          const Divider(),

          // 通知来源开关
          const _SectionHeader(title: '通知来源'),
          ...sourceKeys.map((s) => SwitchListTile(
                title: Text(sourceLabels[s] ?? s),
                subtitle: Text('接收此来源的通知并显示在列表中'),
                value: _sourceEnabled[s] ?? true,
                onChanged: (v) => _setSourceEnabled(s, v),
              )),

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
          const ListTile(
            title: Text('SCUT-Notify'),
            subtitle: Text('华南理工大学新闻通知推送工具'),
            trailing:
                Text('v1.0.0', style: TextStyle(color: Colors.grey)),
          ),
          const ListTile(
            title: Text('数据来源'),
            subtitle: Text('华南理工大学本科生院'),
          ),

          const Divider(),

          const _SectionHeader(title: '调试'),

          // 模拟通知源
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _mockController,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: '[{"title": "测试通知", "url": "https://..."}]',
                border: OutlineInputBorder(),
                labelText: '模拟通知 JSON',
                alignLabelWithHint: true,
              ),
              style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: ElevatedButton.icon(
              onPressed: _saveMockAndRefresh,
              icon: const Icon(Icons.save, size: 18),
              label: const Text('保存并返回刷新'),
            ),
          ),

          const Divider(),

          // 测试按钮
          ListTile(
            title: const Text('发送测试通知'),
            subtitle: const Text('立即推送一条测试通知到通知栏'),
            leading: const Icon(Icons.notifications_active, color: Colors.orange),
            onTap: _sendTestNotification,
          ),
          ListTile(
            title: const Text('启动后台测试（1 分钟）'),
            subtitle: const Text('注册 1 分钟后执行的 WorkManager 任务'),
            leading: const Icon(Icons.timer, color: Colors.blue),
            onTap: _startBackgroundTest,
          ),

          const Divider(),

          // 清除数据
          ListTile(
            title: const Text('清除所有通知'),
            subtitle: const Text('删除数据库中已存储的全部通知数据'),
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            onTap: _clearAll,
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
