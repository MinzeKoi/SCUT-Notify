# SCUT-Notify 设计规格

> 华南理工大学官网新闻通知爬取 + 手机通知推送工具

## 项目信息

- **日期**：2026-07-28（更新于 2026-07-29）
- **状态**：已实现（v1.0），持续迭代
- **目标平台**：Android（红米 Note 14 Pro+，Android 16 / HyperOS 3.0）
- **技术栈**：Flutter 3.44.8 + Dart

---

## 一、需求概述

在安卓手机上实现华南理工大学本科生院新闻通知爬取工具，支持：

1. 从 API 获取最新通知公告（标题、链接）
2. 检测到新通知时，系统通知栏弹出提醒
3. 点击通知跳转系统浏览器打开新闻链接
4. App 内展示新闻列表，支持手动刷新和已读标记
5. ~~后台定时检查~~（workmanager 插件与 Flutter 3.x 不兼容，暂移除）

### 目标 URL

- 本科生院首页 API：`https://jw.scut.edu.cn/zhinan/jw/api/v2/getIndexAdvertisement.do`
- 数据格式：JSON

**实际返回格式：**

```json
{
  "data": [{ "name": "标题", "link": "https://...", "bannerUrl": "https://..." }],
  "success": true
}
```

注意事项：
- 标题字段是 `name`（不是 `title`）
- 没有独立 `id` 字段，用 `link.hashCode` 作为唯一标识
- 没有日期字段

### 约束条件

- 开发机（NixOS）不能长期联网，所有功能运行在安卓手机上
- 用户掌握 Python 基本语法，对安卓开发零基础
- Vibe Coding 模式开发，AI 辅助生成代码
- 可接受手动触发，也加入轻量定时方案
- 不介意杀后台

---

## 二、整体架构

```
┌─────────────────────────────────────────────────┐
│                    Flutter App                    │
│                                                   │
│  ┌──────────┐  ┌──────────┐  ┌───────────────┐  │
│  │  UI 层    │  │ 状态管理 │  │  后台任务层    │  │
│  │ (screens │  │ (Riverpod│  │  (Workmanager │  │
│  │ widgets) │  │ Provider)│  │   定时触发)    │  │
│  └────┬─────┘  └────┬─────┘  └───────┬───────┘  │
│       │             │                │           │
│  ┌────┴─────────────┴────────────────┴────────┐  │
│  │              服务层 (Services)              │  │
│  │  ┌─────────────┐  ┌──────────────────────┐ │  │
│  │  │ FetchService│  │ NotificationService  │ │  │
│  │  │  (HTTP请求) │  │  (本地通知推送)       │ │  │
│  │  └─────────────┘  └──────────────────────┘ │  │
│  │  ┌────────────────────────────────────────┐ │  │
│  │  │          DatabaseService (sqflite)      │ │  │
│  │  └────────────────────────────────────────┘ │  │
│  └─────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────┘
```

### 依赖包

| 包名 | 用途 |
|------|------|
| `http` | HTTP 请求，调用本科院 API |
| `sqflite` | SQLite 本地数据库 |
| `path` | 数据库路径（sqflite 依赖） |
| `workmanager` | 后台定时任务 |
| `flutter_local_notifications` | 系统通知栏推送 |
| `flutter_riverpod` | 状态管理 |
| `url_launcher` | 打开系统浏览器 |
| `intl` | 日期格式化 |

---

## 三、数据库设计

### sqflite 表结构

```sql
CREATE TABLE news (
  id          TEXT PRIMARY KEY,   -- 新闻唯一标识（从 API 提取）
  title       TEXT NOT NULL,       -- 标题
  link        TEXT NOT NULL,       -- 原文链接
  date        TEXT,                -- 发布日期字符串
  source      TEXT DEFAULT 'jw',   -- 来源标识，为后续多源扩展预留
  is_read     INTEGER DEFAULT 0,   -- 0: 未读, 1: 已读
  is_notified INTEGER DEFAULT 0,   -- 0: 未通知, 1: 已通知
  created_at  TEXT NOT NULL        -- 入库时间，ISO 8601 格式
);
```

---

## 四、核心数据流

```
定时/手动触发
     │
     ▼
FetchService.fetchNews()
     │  HTTP GET → 解析 JSON
     │
     ▼
与本地数据库比对 (id NOT IN 已有的 id 列表)
     │
     ├── 无新数据 → 结束
     │
     └── 有新数据 → 批量入库
                      │
                      ▼
               NotificationService.push()
                      │  标题 + 链接
                      ▼
                用户点击通知
                      │
                      ▼
              url_launcher 打开系统浏览器
```

### 新数据判断逻辑

- 以 `id`（API 返回的唯一标识）为判断依据
- 查询本地数据库中不存在的 `id` 即为新数据
- 新数据入库时 `is_notified = 1`（立即标记已通知）
- 不与历史数据关联，避免通知风暴

---

## 五、页面与路由

### 路由表

| 路由 | 页面 | 说明 |
|------|------|------|
| `/` | HomeScreen | 新闻列表 + 手动刷新 |
| `/settings` | SettingsScreen | 检查频率、通知开关 |

### HomeScreen

- 顶部 AppBar：标题 "华工通知"，右侧设置按钮
- 主体：下拉刷新 ListView
  - 每项显示标题、日期、来源标签
  - 未读项标题加粗或高亮
- 点击列表项 → `url_launcher` 打开浏览器 + 标记已读
- 底部：上次检查时间文本
- 手动刷新按钮（FAB 或 AppBar 刷新图标）

### SettingsScreen

- 定时检查频率选择（15 分钟 / 30 分钟 / 1 小时 / 4 小时 / 6 小时）
- 通知开关（开/关）
- 关于信息

---

## 六、文件目录结构

```
scut_notify/
├── shell.nix                          # NixOS 开发环境
├── pubspec.yaml                       # Flutter 依赖声明
├── lib/
│   ├── main.dart                      # 应用入口，初始化服务 + 路由
│   ├── models/
│   │   └── news_item.dart             # 新闻数据模型（Dart 类）
│   ├── services/
│   │   ├── fetch_service.dart         # API 请求与 JSON 解析
│   │   ├── database_service.dart      # sqflite CRUD 操作
│   │   └── notification_service.dart  # 通知推送封装
│   ├── providers/
│   │   └── news_provider.dart         # Riverpod Provider + Notifier
│   ├── screens/
│   │   ├── home_screen.dart           # 新闻列表页
│   │   └── settings_screen.dart       # 设置页
│   └── widgets/
│       └── news_list_item.dart        # 列表项组件
└── test/
    ├── fetch_service_test.dart
    ├── database_service_test.dart
    └── news_provider_test.dart
```

---

## 七、Vibe Coding 质量保证流程

每个模块的开发遵循以下步骤，确保 AI 生成代码的规范性和正确性：

### 7.1 四步质量把关

```
编写代码(AI生成) → flutter analyze → 代码审查(reviewer) → flutter test
```

| 步骤 | 工具/方法 | 说明 |
|------|-----------|------|
| 代码生成 | AI 生成 | 按模块拆分任务，每次只写一个组件/服务 |
| 静态分析 | `flutter analyze` | 检查类型错误、未使用变量、代码风格 |
| 代码审查 | reviewer 子 agent | 新增/修改 > 200 行时触发，检查安全/性能/逻辑 |
| 测试验证 | `flutter test` | 运行单元测试，确认核心逻辑正确 |

### 7.2 模块拆分与任务独立性

- 每个开发任务聚焦单一文件或单一服务
- 禁止 AI 一次生成跨多个模块的大型代码块
- 新 widget 的风格应参考已有 widget，保持一致性

### 7.3 错误处理规范（全局约定）

- 所有 HTTP 请求必须设置超时（10 秒）
- API 返回格式异常时，优雅降级不崩溃
- 数据库操作失败时打印日志并 fallback
- 通知权限被拒绝时不报错，仅跳过通知

### 7.4 代码风格

- Dart 命名：类 `UpperCamelCase`，方法/变量 `lowerCamelCase`，文件名 `snake_case`
- 所有 public API 需要有文档注释（`///`）
- 使用 `const` 构造函数
- 遵循 `flutter_lints` 推荐规则

### 7.5 每完成一个模块后的验证命令

```bash
# 1. 静态分析
flutter analyze

# 2. （如有测试）运行测试
flutter test

# 3. （当代码量足够时）构建 APK 验证
flutter build apk --debug
```

---

## 八、开发环境配置（NixOS）

使用 `shell.nix` 配置项目级开发环境：

```nix
{ pkgs ? import <nixpkgs> { } }:
pkgs.mkShell {
  buildInputs = with pkgs; [
    flutter
    androidenv.androidPkgs_9_0.androidsdk
    jdk17
  ];

  # Android SDK 路径需根据实际调整
  ANDROID_HOME = "${pkgs.androidenv.androidPkgs_9_0.androidsdk}/libexec/android-sdk";
  ANDROID_SDK_ROOT = "${pkgs.androidenv.androidPkgs_9_0.androidsdk}/libexec/android-sdk";

  # Flutter 配置
  FLUTTER_ROOT = "${pkgs.flutter}";

  shellHook = ''
    echo "Flutter 开发环境已激活"
    flutter doctor
  '';
}
```

开发流程：

```bash
# 进入开发环境
nix-shell

# 创建项目（首次）
flutter create scut_notify

# 运行到手机（USB 连接 + 开启调试模式）
flutter run
```

> **注意**：具体 Android SDK 包名可能随 NixOS channel 版本变化，需在开发时确认。

---

## 九、扩展预留

为后续添加其他页面（教务处、研究生院等）预留：

1. `source` 字段区分来源
2. `FetchService` 支持传入 URL，不同来源调用不同 API
3. UI 列表可按来源筛选（后续可加 Tab 切换）
4. 当前版本只实现单一来源（本科生院），架构上不硬编码

---

## 十、检查清单

- [x] 爬取目标已明确
- [x] 技术栈已选定（Flutter）
- [x] 数据库结构已设计
- [x] 数据流已定义
- [x] 页面路由已规划
- [x] 文件结构已确定
- [x] Vibe Coding 质量流程已制定
- [x] 开发环境方案已有
- [x] 扩展性已预留
