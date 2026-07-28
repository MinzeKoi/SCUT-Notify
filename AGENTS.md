# SCUT-Notify — AI 开发指南

## 项目简介

华南理工大学新闻通知爬取 + 手机推送 Flutter 应用。从本科生院 API 拉取通知公告，本地 SQLite 存储，系统通知栏推送，点击跳转浏览器。

## 开发环境

- **OS**: NixOS
- **Flutter SDK**: 官方 3.44.8（非 Nix 包，因 Nix 包装缺 Android libflutter.so）
- **Android SDK**: Nix `androidenv` 提供（`shell.nix` 自动配置）
- **Java**: JDK 17（Nix 提供）

进入开发环境：

```bash
nix-shell                      # 进入后自动配置 Android SDK + Flutter + 代理 + patchelf
```

## 关键注意事项

### NixOS 专有问题

1. **AAPT2 动态链接**：Gradle 下载的 aapt2 是 FHS 二进制，NixOS 无法运行。shellHook 中用 `patchelf` 自动修复。如果遇到 AAPT2 错误，手动执行：
   ```bash
   NIX_LD=$(cat $NIX_CC/nix-support/dynamic-linker)
   find ~/.gradle/caches -name "aapt2" -type f -exec patchelf --set-interpreter "$NIX_LD" {} \;
   ```

2. **Flutter SDK 二进制**：官方 SDK 的 dart 等二进制也需要 patchelf，shellHook 已自动处理。

3. **代理**：shellHook 默认设置 `http_proxy=http://127.0.0.1:7890`。如需修改，编辑 `shell.nix`。

### API 格式

当前 API：`https://jw.scut.edu.cn/zhinan/jw/api/v2/getIndexAdvertisement.do`

返回格式：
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
- `link` 可能是完整 URL 或相对路径，代码会自动补全

### 架构变更

- **workmanager 已移除**：与 Flutter 3.x 不兼容。当前为纯手动触发，无后台定时。
- **构建方式**：只构建 release APK（debug 引擎 Nix 不可用），使用 `--split-per-abi`

## 构建命令

```bash
nix-shell
cd scut_notify
flutter pub get
flutter analyze
flutter test
flutter build apk --split-per-abi
adb install build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

## 文件结构

```
scut_notify/
├── lib/
│   ├── main.dart                      # 应用入口
│   ├── models/news_item.dart          # 数据模型
│   ├── services/
│   │   ├── fetch_service.dart         # API 爬虫 + JSON 解析
│   │   ├── database_service.dart      # SQLite 数据库（单例）
│   │   └── notification_service.dart  # 通知推送 + 权限请求
│   ├── providers/news_provider.dart   # Riverpod 状态管理
│   ├── screens/
│   │   ├── home_screen.dart           # 新闻列表主页
│   │   └── settings_screen.dart       # 设置页面
│   └── widgets/news_list_item.dart    # 列表项组件
└── test/
    ├── database_service_test.dart
    ├── fetch_service_test.dart
    ├── news_provider_test.dart
    └── widget_test.dart
```

## 已知问题

- [ ] 点击通知后未跳转浏览器（Android 13+ 需在 manifest 中声明 VIEW intent）
- [ ] 当前 API 对应错误栏位，需替换为正确 API
- [ ] 无后台定时检查（workmanager 不兼容，纯手动刷新）
