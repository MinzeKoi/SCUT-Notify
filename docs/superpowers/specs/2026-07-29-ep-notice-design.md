# 电力学院通知爬取 — 设计规格

> 为 SCUT-Notify 添加电力学院多栏目 HTML 页面爬取能力

## 项目信息

- **日期**：2026-07-29
- **状态**：设计已确认，待实现
- **前置**：v1.0 + 后台定时检查已完成

---

## 一、目标

在现有本科生院 API 爬取基础上，新增电力学院官网 HTML 页面的通知爬取，支持 3 个栏目。

## 二、技术选型

| 组件 | 版本 | 说明 |
|------|------|------|
| html | ^0.15.0 | Dart HTML DOM 解析库，提取列表页数据 |
| http | 已有 | HTTP 请求 |

## 三、数据源

| 栏目 | 列表页 URL | source 标签 |
|------|-----------|-------------|
| 教职工通知 | `https://www2.scut.edu.cn/ep/5224/list.htm` | `ep_5224` |
| 本科生通知 | `https://www2.scut.edu.cn/ep/5225/list.htm` | `ep_5225` |
| 研究生通知 | `https://www2.scut.edu.cn/ep/5226/list.htm` | `ep_5226` |

每栏目爬取 **2 页**（每页 10 条，共 20 条/栏目），总计 60 条。

详情页 URL 模板：
```
https://www2.scut.edu.cn/ep/{year}/{MMdd}/c{columnId}a{articleId}/page.htm
```

## 四、HTML 解析方案

使用 `html` package 解析 DOM。每页的每条通知结构：

```html
<span class="news_title">
  <a href="/ep/2026/0720/c5224a632753/page.htm" title="关于...的通知">
    关于...的通知
  </a>
</span>
<span class="news_meta">2026-07-20</span>
```

解析逻辑：
1. 选择所有 `.news_title a` 元素 → 获取 `title` 和 `href`
2. 选择所有 `.news_meta` 元素 → 获取日期文本
3. 从 `href` 中提取 `c{columnId}a{articleId}` 作为唯一 ID

## 五、架构变更

### FetchService 新增方法

```
FetchService
├── fetchNews()                  → JSON API（本科生院，不变）
├── fetchEpNews()                → HTML 爬取（电力学院 3 栏目 × 2 页）
│   ├── _fetchEpPage(url)        → HTTP GET HTML
│   └── _parseEpPage(html)       → 解析为 List<NewsItem>
└── fetchAll()                   → 汇总：
       fetchNews() + fetchEpNews()
```

### NewsNotifier 改动

`refresh()` 和 `scheduledCheck()` 中：
- 原来：`fetchedItems = await _fetchService.fetchNews()`
- 改为：`fetchedItems = await _fetchService.fetchAll()`

### source 标签映射

`NewsListItem._sourceLabel()` 新增：

```dart
'ep_5224' → '电力教职工'
'ep_5225' → '电力本科生'
'ep_5226' → '电力研究生'
'jw' → '本科生院'
```

## 六、文件改动

| # | 文件 | 操作 | 说明 |
|---|------|------|------|
| 1 | `pubspec.yaml` | 修改 | 添加 `html: ^0.15.0` |
| 2 | `lib/services/fetch_service.dart` | 修改 | 新增 `fetchEpNews()`、`_fetchEpPage()`、`_parseEpPage()`、`fetchAll()` |
| 3 | `lib/providers/news_provider.dart` | 修改 | `refresh()` 和 `scheduledCheck()` 改用 `fetchAll()` |
| 4 | `lib/widgets/news_list_item.dart` | 修改 | `_sourceLabel()` 新增电力学院三个标签 |

## 七、注意事项

- 电力学院页面使用 GBK/UTF-8 编码（需确认），http 响应需正确解码
- 首页 HTML 结构可能随网站改版变化，解析逻辑需容错
- 电力学院没有 `id` 字段，用 `c{columnId}a{articleId}` 作为唯一标识
- 网络请求增加，`fetchAll()` 会发 1 次本科院请求 + 6 次电力学院请求（3 栏目 × 2 页），总耗时约 5-10 秒
