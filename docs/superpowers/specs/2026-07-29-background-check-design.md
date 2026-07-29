# 定时后台检查 — 设计规格

> 为 SCUT-Notify 添加 workmanager 后台定时检查功能

## 项目信息

- **日期**：2026-07-29
- **状态**：设计已确认，待实现
- **前置**：v1.0 基础功能已完成

---

## 一、目标

在现有手动刷新基础上，添加 workmanager 后台定时检查，使 App 能在被杀后台后仍定期检查新通知并推送。

## 二、技术选型

| 组件 | 版本 | 说明 |
|------|------|------|
| workmanager | ^0.9.0 | Flutter 社区维护，federated architecture，兼容 Flutter 3.x |
| shared_preferences | 已有 | 存储用户选择的检查频率 |

## 三、架构变更

```
┌─────────────────────────────────────────┐
│              main.dart                   │
│  ┌─────────────────────────────────┐    │
│  │ callbackDispatcher (顶层函数)    │    │
│  │  - 后台只做：抓取 + 存储        │    │
│  │  - 不推送通知（headless 限制）  │    │
│  └─────────────────────────────────┘    │
│  ┌─────────────────────────────────┐    │
│  │ main()                           │    │
│  │  - registerPeriodicTask(1h)     │    │
│  │  - 频率从 SharedPreferences 读取 │    │
│  └─────────────────────────────────┘    │
└─────────────────────────────────────────┘
```

**为什么后台不推送通知？** — callbackDispatcher 运行在 headless Flutter engine 中，`flutter_local_notifications` 可能不可用。后台只做数据抓取和存储。用户下次打开 App 时，HomeScreen 加载数据时会发现新数据并通过 NotificationService 推送。

## 四、数据流

```
定时触发 (WorkManager)
    │
    ▼
callbackDispatcher()
    │
    ├─ FetchService.fetchNews()
    │      ↓
    ├─ DatabaseService.getNewIds()
    │      ↓
    ├─ DatabaseService.insertNewsBatch()  ← 只存储，不推送
    │
    ▼
用户下次打开 App
    │
    ▼
NewsNotifier 初始化 → _loadFromDatabase()
    │
    ├─ 检测到新数据 → pushMultiple() → 通知栏推送
    │
    ▼
用户看到新通知
```

## 五、文件改动

| # | 文件 | 操作 | 说明 |
|---|------|------|------|
| 1 | `pubspec.yaml` | 修改 | 添加 `workmanager: ^0.9.0` |
| 2 | `lib/main.dart` | 修改 | 添加 callbackDispatcher + registerPeriodicTask |
| 3 | `AndroidManifest.xml` | 修改 | 恢复 `RECEIVE_BOOT_COMPLETED` 权限 |
| 4 | `lib/screens/settings_screen.dart` | 修改 | 频率选项调整为 1h 默认 + 标注"重启生效" |

**不修改的文件：**
- `news_provider.dart` — `scheduledCheck()` 方法已存在，无需改动
- 其他服务层 — 不变

## 六、注意事项

### HyperOS 兼容

小米 HyperOS 默认阻止应用后台启动。安装后需引导用户：

1. 设置 → 应用 → SCUT-Notify → 开启「自启动」
2. 设置 → 应用 → SCUT-Notify → 电池 → 「无限制」

### WorkManager 限制

- 最小间隔 15 分钟（Android 限制）
- 系统可能在低电量时延迟执行
- callbackDispatcher 中不能使用 Flutter plugin（headless engine 限制）

## 七、测试要点

1. 安装后等待约 1 小时，检查是否有新数据入库
2. 手动杀后台后，检查 WorkManager 是否仍能触发
3. 修改频率设置，重启 App 后检查频率是否更新
