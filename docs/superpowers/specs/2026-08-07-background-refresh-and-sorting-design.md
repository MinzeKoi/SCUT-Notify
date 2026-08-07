# 排序修复 + 打开自动检测 + 前台服务后台检查

> 日期：2026-08-07

## 概述

三个相关联的功能改进：

1. **排序修复**：全部 Tab 的通知按发布日期降序排列（目前因日期格式不一致导致按来源分组）
2. **打开自动检测**：每次打开应用自动检查距上次刷新是否太久，是则静默刷新
3. **前台服务后台检查**：应用退到后台后通过前台服务常驻通知栏，实现可靠的定时检查和新通知推送

## 设计决策

| 决策 | 选项 | 理由 |
|------|------|------|
| 后台方案 | 前台服务（flutter_foreground_task） | WorkManager 不可靠；用户接受常驻通知（仅后台时显示） |
| 常驻通知时机 | 仅后台时显示 | 前台干净，体验更好 |
| 前台服务类型 | specialUse | Android 16 目标设备，dataSync 有 6 小时超时限制 |
| 打开检测阈值 | 跟随设置里的检查间隔 | 与后台一致，逻辑统一 |
| 排序字段 | 发布日期（date） | 用户明确要求按时间排序 |

---

## 1. 排序修复

### 问题

本科生院 API 返回 `createDate` 格式为 `"MM.dd"`（无年份），电力学院爬取为 `"yyyy-MM-dd"`。字符串比较时 `"2026-07-20"` > `"07.20"`，导致电力学院通知永远排在本科生院前面，看起来像按来源分组。

### 方案

新增日期解析工具函数，排序时归一化后再比较：

```
parseDate(String?) → DateTime?
  - "yyyy-MM-dd"      → DateTime
  - "MM.dd"           → 补年份：月份 > 当前月份 → 去年，否则今年
  - "yyyy.MM.dd"      → DateTime
  - null / 无法解析   → null
```

排序逻辑改为：

```
filtered.sort((a, b) {
  final da = parseDate(a.date);
  final db = parseDate(b.date);
  if (da == null && db == null) return 0;
  if (da == null) return 1;   // null 排最后
  if (db == null) return -1;
  return db.compareTo(da);    // 降序
});
```

**排序在 `home_screen.dart` 表现层执行**，不修改数据库已有数据，兼容历史数据。

### 涉及文件

- 新增 `lib/services/date_utils.dart` — `parseDate` 函数
- 修改 `lib/screens/home_screen.dart` — sorting 逻辑
- 新增 `test/date_utils_test.dart` — 覆盖各格式 + 跨年边界

---

## 2. 打开应用自动检测

### 问题

`last_check_time` 目前仅在手动 `refresh()` 时更新，`scheduledCheck()` 不更新。WorkManager 后台任务失败后，打开应用不做检测，用户每次需手动刷新。

### 方案

- `scheduledCheck()` 成功后补写 `last_check_time`（与 `refresh()` 一致）
- NewsNotifier 增加 `_isChecking` 标志防止并发检查
- HomeScreen `initState` 中：
  1. 读取 `last_check_time` 和 `check_interval_minutes`
  2. 若距上次检查超过间隔 → 调用 `scheduledCheck()`（不显示 loading，不触发 UI 刷新 spinner）
  3. 无论是否超出间隔，都正常 `_loadFromDatabase()`

### 涉及文件

- 修改 `lib/providers/news_provider.dart` — `scheduledCheck` 补写时间 + 防并发标志
- 修改 `lib/screens/home_screen.dart` — `initState` 自动检测逻辑

---

## 3. 前台服务后台检查

### 问题

WorkManager 0.9.0 在 Android 13+ 上不可靠（系统省电策略延迟/抑制执行），新通知无法及时推送。

### 方案

引入 `flutter_foreground_task` 包，通过 Android 前台服务 + 常驻通知保证后台存活：

**生命周期**
```
AppLifecycleListener:
  paused（退到后台）→ 启动前台服务（常驻通知："华工通知 · 后台运行中"）
  resumed（回到前台）→ 停止服务，移除常驻通知
```

**服务内定时检查**
- 服务启动时读取设置（检查间隔、来源开关、推送开关）
- 按间隔周期性：`fetchAll` → 比对 → 新通知入库 + 系统通知推送
- 复用现有 `FetchService` / `DatabaseService` / `NotificationService`
- 每次检查成功后写入 `last_check_time`

**Android 14+ 前台服务类型**
- 使用 `specialUse` 类型（无时长限制，适合 Android 16）
- Manifest 声明：`FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_SPECIAL_USE` 权限
- Service 标签：`android:foregroundServiceType="specialUse"`

**设置页联动**
- 检查间隔修改后**实时生效**（若服务正在运行则重启）
- 更新旧文案"频率更改将在下次启动应用时生效" → "实时生效"
- 来源开关/推送开关：服务每次检查前重新读取

### 对 WorkManager 的处理

前台服务接管后台检查后，WorkManager 相关代码（main.dart 中的 `callbackDispatcher`、`registerPeriodicTask`、settings 中的 `_startBackgroundTest`）可保留不变，不再注册 periodic task（或保留但降低权重）。实现时确认是否需要完全移除或保持并存。

### 涉及文件

- `pubspec.yaml` — 新增 `flutter_foreground_task` 依赖
- `lib/main.dart` — `AppLifecycleListener` 启停前台服务，移除/禁用 WorkManager 注册
- `android/app/src/main/AndroidManifest.xml` — 权限 + foregroundServiceType
- `lib/screens/settings_screen.dart` — 间隔实时生效 + 文案更新

---

## 4. 验证

- [ ] `flutter analyze` 无错误
- [ ] `flutter test` 全部通过（含新增 `date_utils_test.dart`）
- [ ] `flutter build apk --split-per-abi` 构建成功
- [ ] 真机验证：
  - 全部 Tab 通知按发布日期降序排列
  - 退出应用后稍等再打开，触发自动检测
  - 退到后台后通知栏出现常驻通知
  - 发布新通知后系统通知栏弹出
  - 点击通知跳转浏览器
  - 回到前台后常驻通知消失
- [ ] 长时间后台运行（30 分钟+）服务不中断

---

## 5. 风险与注意事项

- **flutter_foreground_task 兼容性**：需确认与当前 Flutter SDK 3.44.8 及 Android SDK 版本的兼容性，实现时检查 pub.dev 最新版本
- **前台服务有轻微耗电增加**：用户知情
- **Android 16 前台服务限制**：specialUse 类型需 manifest 声明合理性，自装 APK 无需 Play 审核
- **sqflite 多 isolate**：flutter_foreground_task 的任务回调运行在服务 isolate，sqflite 支持跨 isolate 打开同一数据库文件（已验证）
- **shared_preferences**：可能在 isolate 中表现不同，建议在启动服务前通过参数传递所需设置，或在 task handler 中重新读取
